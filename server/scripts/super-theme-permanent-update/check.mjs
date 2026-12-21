// Preflight on a candidate copy of the runtime (argv[2]): no database, no network, no service environment.
// Imports the new superThemeService.js next to the live modules it depends on.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const root = resolve(process.argv[2] || process.cwd());
const source = readFileSync(resolve(root, 'superThemeService.js'), 'utf8');
assert(!source.includes('membershipAnniversary'), 'claims no longer last one calendar year');
const module = await import(pathToFileURL(resolve(root, 'superThemeService.js')).href);
assert.equal(typeof module.claimSuperTheme, 'function');
assert.equal(module.SUPER_THEME_ID, 'obsidian-archive');
assert.equal(new Date(module.SUPER_THEME_PERMANENT_EXPIRES_AT).toISOString(), '9999-12-31T15:59:59.000Z');
const catalog = await import(pathToFileURL(resolve(root, 'themeCatalog.js')).href);
assert.deepEqual([...catalog.SUPER_CLAIM_THEME_IDS], ['obsidian-archive', 'celestial-vault']);
const migration = readFileSync(resolve(root, 'migrations', '041_super_theme_permanent.sql'), 'utf8');
assert(migration.includes("TIMESTAMPTZ '9999-12-31 23:59:59+08'"), '041 uses the same date as new claims');
assert(/c\.acquisition = 'SUPER_CLAIM'/.test(migration), '041 only touches exclusive-theme grants');
console.log('PASS: candidate superThemeService.js grants exclusive themes long-term and loads with the live modules');
