/* rulescheck.mjs — runs tools/rules.cases.mjs against database.rules.json with the offline interpreter (tools/rulesengine.mjs).
   node tools/rulescheck.mjs            all cases
   node tools/rulescheck.mjs --selftest also proves the check can fail: it breaks the rules on purpose (5 different ways) and requires failures each time
   Exit code 1 on any failure. The real emulator version is tools/rules.emulator.test.mjs (same table). */
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { createEngine, setAt, clone } from './rulesengine.mjs';
import { CASES, USERS } from './rules.cases.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const rulesText = readFileSync(join(here, '..', 'database.rules.json'), 'utf8');
const NOW = 1_800_000_000_000;
const inject = v => (v === 'TS' ? NOW : Array.isArray(v) ? v.map(inject) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, inject(x)])) : v);
const split = p => p.split('/').filter(Boolean);

function runAll(text) {
  const engine = createEngine(JSON.parse(text)), out = [];
  for (const c of CASES) {
    const auth = USERS[c.who] === null ? null : USERS[c.who], path = split(c.path), db = inject(clone(c.db) || {}), value = inject(c.value);
    let got = 'deny', why = '';
    if (c.op === 'read') got = engine.canRead(db, path, auth, NOW) ? 'allow' : 'deny';
    else if (c.op === 'set') { const r = engine.write(db, path, value, auth, NOW); got = r.ok ? 'allow' : 'deny'; why = r.reason || ''; }
    else if (c.op === 'remove') { const r = engine.write(db, path, null, auth, NOW); got = r.ok ? 'allow' : 'deny'; why = r.reason || ''; }
    else if (c.op === 'update') {                                           // a multi-path update: every child must be writable, and the final state must validate
      let cur = db, ok = true;
      for (const [k, v] of Object.entries(value)) { const r = engine.write(cur, path.concat(k), v, auth, NOW); if (!r.ok) { ok = false; why = r.reason; break; } cur = r.db; }
      got = ok ? 'allow' : 'deny';
    }
    out.push({ id: c.id, who: c.who, expect: c.expect, got, pass: got === c.expect, why });
  }
  return out;
}

const res = runAll(rulesText);
const failed = res.filter(r => !r.pass);
for (const r of res) console.log((r.pass ? 'PASS ' : 'FAIL ') + r.id.padEnd(92) + ' [' + r.who + '] expected ' + r.expect + (r.pass ? '' : ', got ' + r.got + (r.why ? ' (' + r.why + ')' : '')));
console.log('\n' + (res.length - failed.length) + ' / ' + res.length + ' cases agree with database.rules.json');

let selfOk = true;
if (process.argv.includes('--selftest')) {
  const breaks = {
    'owner email check removed from main_penguin': t => t.replace("(newData.val() !== 'main_penguin' || (auth.token.email_verified === true && auth.token.email === 'josaphatkychiloz@gmail.com')) && ", ''),
    'Villa plot test removed from presence': t => t.replace("newData.child('x').val() < 1600 ||", 'true ||'),
    "owners' floor test removed from presence": t => t.replace("newData.child('x').val() < 65 ||", 'true ||'),
    'ships: the wheel can be snatched': t => t.replace("data.child('uid').val() === auth.uid || data.child('on').val() === 0 ||", 'true ||'),
    'players: anyone may write any profile': t => t.replace("\"auth != null && auth.uid === $uid\",\n        \".validate\": \"newData.hasChildren(['name'", "\"auth != null\",\n        \".validate\": \"newData.hasChildren(['name'"),
    'world writable by every signed-in user': t => t.replace(/("\.write": ")auth != null && auth\.token\.email_verified === true && \(auth\.token\.email === 'josaphatkychiloz@gmail\.com' \|\| auth\.token\.email === 'spikesam019@gmail\.com'\)(",\n      "\.validate": "newData\.hasChildren\(\['dayMinutes')/, '$1auth != null$2'),
    'chat text length limit removed': t => t.replace('newData.val().length > 0 && newData.val().length <= 120', 'true')
  };
  console.log('\nSelf-test: the check must FAIL when the rules are broken on purpose');
  for (const [name, f] of Object.entries(breaks)) {
    const broken = f(rulesText);
    if (broken === rulesText) { console.log('  ?? could not apply break: ' + name); selfOk = false; continue; }
    const n = runAll(broken).filter(r => !r.pass).length;
    console.log('  ' + (n > 0 ? 'caught ' : 'MISSED ') + String(n).padStart(2) + ' failing case(s)  <- ' + name);
    if (n === 0) selfOk = false;
  }
}
mkdirSync(join(here, 'reports'), { recursive: true });
writeFileSync(join(here, 'reports', 'rulescheck.json'), JSON.stringify({ when: new Date().toISOString(), engine: 'offline interpreter', total: res.length, failed: failed.length, selftest: process.argv.includes('--selftest') ? selfOk : null, cases: res }, null, 1));
console.log(failed.length === 0 && selfOk ? '\nRULES CHECK: PASS' : '\nRULES CHECK: FAIL');
process.exit(failed.length === 0 && selfOk ? 0 : 1);
