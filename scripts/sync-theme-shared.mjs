// 开源轻页（legado-harmony）和万象轻页（qingye-plugin-reader）共用主题包格式层和桌面主题编辑器：
// 下面列的文件两个仓库要逐字一致（只忽略换行符），包括编辑器的 package.json：两个仓库打出的 exe 完全相同，只需打一个。
//
//   node scripts/sync-theme-shared.mjs --check          比对，有不同时列出来并以 1 退出；找不到另一个仓库时跳过
//   node scripts/sync-theme-shared.mjs --push           把这个仓库的版本写到另一个仓库（只写不同的文件）
//   node scripts/sync-theme-shared.mjs --push --prune   同上，并删掉另一个仓库里共用目录下多出来的文件
//   --other <路径>  另一个仓库的位置；默认找同级目录，也可用环境变量 QY_THEME_OTHER_REPO
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const REPOS = { 'io.legado.read': 'legado-harmony', 'io.qingye.modular': 'qingye-plugin-reader' };
/** 逐个比对的文件。 */
const FILES = [
  'entry/src/main/ets/theme/share/ProgressTrackImage.ts',
  'entry/src/main/ets/theme/share/ThemePackageFormat.ts',
  'entry/src/main/ets/theme/share/ZipEntryInspector.ts',
  'scripts/sync-theme-shared.mjs',
  'tools/theme-editor/.gitignore',
  'tools/theme-editor/README.md',
  'tools/theme-editor/package.json',
  'tools/theme-editor/package-lock.json',
  'tools/theme-editor/tsconfig.json',
  'tools/theme-editor/vite.config.ts'
];
/** 整个目录共用（递归）；EXCLUDED 里的是生成文件。 */
const DIRS = ['tools/theme-editor/src', 'tools/theme-editor/test', 'tools/theme-editor/scripts', 'tools/theme-editor/electron',
  'tools/theme-editor/icon'];
const EXCLUDED = new Set(['tools/theme-editor/src/core/builtinThemes.json']);

function bundleOf(root) {
  const file = path.join(root, 'AppScope', 'app.json5');
  if (!fs.existsSync(file)) return '';
  const m = /"bundleName"\s*:\s*"([^"]+)"/.exec(fs.readFileSync(file, 'utf8'));
  return m && REPOS[m[1]] ? m[1] : '';
}

function otherRepo(argv) {
  const at = argv.indexOf('--other');
  const own = bundleOf(repo);
  if (!own) throw new Error(`${repo} 不是开源轻页或万象轻页的仓库`);
  const candidates = [at >= 0 ? argv[at + 1] : '', process.env.QY_THEME_OTHER_REPO || '',
    ...Object.entries(REPOS).filter(([bundle]) => bundle !== own).map(([, dir]) => path.resolve(repo, '..', dir))];
  for (const candidate of candidates.filter(Boolean)) {
    const bundle = bundleOf(path.resolve(candidate));
    if (bundle && bundle !== own) return path.resolve(candidate);
  }
  return '';
}

function walk(root, dir) {
  const abs = path.join(root, dir);
  if (!fs.existsSync(abs)) return [];
  const out = [];
  for (const entry of fs.readdirSync(abs, { withFileTypes: true })) {
    const rel = `${dir}/${entry.name}`;
    if (entry.isDirectory()) out.push(...walk(root, rel));
    else if (!EXCLUDED.has(rel)) out.push(rel);
  }
  return out;
}

const read = (root, rel) => {
  const file = path.join(root, rel);
  return fs.existsSync(file) ? fs.readFileSync(file) : null;
};
const isText = (bytes) => !bytes.subarray(0, 8000).includes(0);
const normalized = (bytes) => (isText(bytes) ? Buffer.from(bytes.toString('utf8').replace(/\r\n/g, '\n')) : bytes);
const same = (a, b) => !!a && !!b && normalized(a).equals(normalized(b));

/** 写到目标时沿用目标文件原来的换行符；新文件沿用来源的。 */
function converted(source, target) {
  if (!isText(source) || !target || !isText(target)) return source;
  const text = source.toString('utf8').replace(/\r\n/g, '\n');
  return Buffer.from(target.includes(Buffer.from('\r\n')) ? text.replace(/\n/g, '\r\n') : text);
}

export function compare(from, to) {
  const ownFiles = new Set([...FILES, ...DIRS.flatMap((dir) => walk(from, dir))]);
  const changed = [];
  const missing = [];
  for (const rel of [...ownFiles].sort()) {
    const source = read(from, rel);
    if (!source) continue;
    const target = read(to, rel);
    if (!target) missing.push(rel);
    else if (!same(source, target)) changed.push(rel);
  }
  const extra = DIRS.flatMap((dir) => walk(to, dir)).filter((rel) => !ownFiles.has(rel)).sort();
  return { changed, missing, extra };
}

function main(argv) {
  const other = otherRepo(argv);
  if (!other) {
    console.log('没找到另一个仓库（同级目录、--other 或 QY_THEME_OTHER_REPO），跳过主题共用代码比对');
    return 0;
  }
  const { changed, missing, extra } = compare(repo, other);
  const label = path.basename(other);
  if (argv.includes('--push')) {
    for (const rel of [...changed, ...missing]) {
      const target = path.join(other, rel);
      fs.mkdirSync(path.dirname(target), { recursive: true });
      fs.writeFileSync(target, converted(read(repo, rel), read(other, rel)));
      console.log(`${missing.includes(rel) ? '新增' : '更新'} ${label}/${rel}`);
    }
    if (argv.includes('--prune')) {
      for (const rel of extra) {
        fs.rmSync(path.join(other, rel));
        console.log(`删除 ${label}/${rel}`);
      }
    } else if (extra.length) {
      console.log(`${label} 里多出 ${extra.length} 个文件（加 --prune 删除）：\n  ${extra.join('\n  ')}`);
    }
    if (!changed.length && !missing.length) console.log(`主题共用代码与 ${label} 已一致`);
    return 0;
  }
  const lines = [...changed.map((rel) => `不同  ${rel}`), ...missing.map((rel) => `${label} 缺  ${rel}`),
    ...extra.map((rel) => `${label} 多  ${rel}`)];
  if (!lines.length) {
    console.log(`主题共用代码与 ${label} 一致`);
    return 0;
  }
  console.log(`主题共用代码与 ${label} 不一致（在改动的那个仓库里运行 --push 同步过去）：\n  ${lines.join('\n  ')}`);
  return 1;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main(process.argv.slice(2));
}
