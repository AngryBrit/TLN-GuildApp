// Test runner: syntax-checks every addon .lua file (Lua 5.1 grammar), checks the TOC lists
// every file and the version matches everywhere, then runs each tests/test_*.lua in a fresh
// Lua VM with WoW API stubs.
// Usage: npm test

const fs = require('fs');
const path = require('path');
const luaparse = require('luaparse');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');

const root = path.join(__dirname, '..');
const addonDir = path.join(root, 'TheLordNelson');
let failed = 0;

function walk(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap(d =>
    d.isDirectory() ? walk(path.join(dir, d.name)) : [path.join(dir, d.name)]);
}
const rel = f => path.relative(addonDir, f).replace(/\\/g, '/');

// 1. Syntax
const luaFiles = walk(addonDir).filter(f => f.endsWith('.lua'));
for (const f of luaFiles) {
  try {
    luaparse.parse(fs.readFileSync(f, 'utf8'), { luaVersion: '5.1' });
  } catch (e) {
    failed++;
    console.log(`SYNTAX FAIL  ${rel(f)}: ${e.message}`);
  }
}
console.log(`Syntax OK    ${luaFiles.length - failed} of ${luaFiles.length} files`);

// 2. TOC lists every file, and every listed file exists
const toc = fs.readFileSync(path.join(addonDir, 'TheLordNelson.toc'), 'utf8')
  .split(/\r?\n/).map(l => l.trim()).filter(l => l && !l.startsWith('#'))
  .map(l => l.replace(/\\/g, '/'));
for (const f of toc) {
  if (!fs.existsSync(path.join(addonDir, f))) { failed++; console.log(`TOC FAIL     ${f} is listed but missing`); }
}
for (const f of luaFiles.map(rel)) {
  if (!toc.includes(f)) { failed++; console.log(`TOC FAIL     ${f} isn't listed in the TOC`); }
}

// 3. One version everywhere: VERSION, the TOC, Init.lua's fallback and the demo's Settings text.
//    release.ps1 stamps all four; this catches a hand edit that missed one.
{
  const read = f => fs.readFileSync(path.join(root, f), 'utf8');
  const version = read('VERSION').trim();
  const found = {
    'TheLordNelson.toc': (read('TheLordNelson/TheLordNelson.toc').match(/^## Version:\s*(\S+)/m) || [])[1],
    'Core/Init.lua': (read('TheLordNelson/Core/Init.lua').match(/GetAddOnMetadata\(ADDON, "Version"\)\) or "([^"]+)"/) || [])[1],
    'demo/index.html': (read('demo/index.html').match(/Version (\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?)\.\s/) || [])[1],
  };
  const wrong = Object.entries(found).filter(([, v]) => v !== version);
  wrong.forEach(([f, v]) => { failed++; console.log(`VERSION FAIL ${f} says ${v || 'nothing'}, VERSION says ${version}`); });
  if (!wrong.length) console.log(`Version OK   ${version} in VERSION, the TOC, Init.lua and the demo`);
}

// 3b. Every raid in EV.RAIDS has its pictures (tools/make_icon.py makes them from docs/images/raids).
{
  const events = fs.readFileSync(path.join(addonDir, 'Modules/Events.lua'), 'utf8');
  const block = (events.match(/EV\.RAIDS = \{([\s\S]*?)\n\}/) || [])[1] || '';
  const ids = [...block.matchAll(/\bid = "([a-z0-9]+)"/g)].map(m => m[1]);
  const missing = ids.flatMap(id => [`${id}.tga`, `${id}-small.tga`])
    .filter(f => !fs.existsSync(path.join(addonDir, 'Media', 'raids', f)));
  missing.forEach(f => { failed++; console.log(`ART FAIL     Media/raids/${f} is missing: run tools/make_icon.py`); });
  if (!ids.length) { failed++; console.log('ART FAIL     couldn\'t read EV.RAIDS from Modules/Events.lua'); }
  else if (!missing.length) console.log(`Art OK       pictures for ${ids.length} raid(s)`);
}

// 3c. Every game sound in TLN.GAME_SOUNDS has its file (tools/make_sounds.py makes them).
{
  const init = fs.readFileSync(path.join(addonDir, 'Core/Init.lua'), 'utf8');
  const names = [...((init.match(/TLN\.GAME_SOUNDS = \{([^}]*)\}/) || [])[1] || '').matchAll(/"(\w+)"/g)].map(m => m[1]);
  const missing = names.filter(n => !fs.existsSync(path.join(addonDir, 'Media', 'sounds', n + '.ogg')));
  missing.forEach(n => { failed++; console.log(`SOUND FAIL   Media/sounds/${n}.ogg is missing: run tools/make_sounds.py`); });
  if (!names.length) { failed++; console.log('SOUND FAIL   couldn\'t read TLN.GAME_SOUNDS from Core/Init.lua'); }
  else if (!missing.length) console.log(`Sounds OK    ${names.length} game sounds`);
}

// 4. Logic tests
const logicFiles = toc.filter(f => !f.startsWith('UI/')).map(f => path.join(addonDir, f).replace(/\\/g, '/'));
const tests = fs.readdirSync(__dirname).filter(f => /^test_.*\.lua$/.test(f));
for (const t of tests) {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  const run = (code, name) => {
    if (lauxlib.luaL_loadbuffer(L, code, null, to_luastring(name)) !== 0 || lua.lua_pcall(L, 0, 0, 0) !== 0) {
      throw new Error(lua.lua_tojsstring(L, -1));
    }
  };
  try {
    run(to_luastring(`ADDON_FILES = {${logicFiles.map(f => JSON.stringify(f)).join(',')}}`), 'files');
    run(new Uint8Array(fs.readFileSync(path.join(__dirname, 'stubs.lua'))), '@stubs.lua');
    run(new Uint8Array(fs.readFileSync(path.join(__dirname, t))), '@' + t);
    lua.lua_getglobal(L, to_luastring('CHECKS'));
    console.log(`PASS         ${t} (${lua.lua_tonumber(L, -1)} checks)`);
  } catch (e) {
    failed++;
    console.log(`FAIL         ${t}\n             ${e.message}`);
  }
}

console.log(failed ? `\n${failed} problem(s) found` : '\nAll good');
process.exit(failed ? 1 : 0);
