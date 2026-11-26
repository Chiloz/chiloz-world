/* rules.emulator.test.mjs — runs tools/rules.cases.mjs against database.rules.json on the REAL Firebase Realtime Database emulator.
   (The sandbox Phase 4 was built in cannot download the emulator JAR, so `node tools/rulescheck.mjs` is what ran there. Please run this one on your machine:
   if it disagrees with rulescheck, the emulator is right and the engine/rules need a fix.)

   One-time:   cd tools && npm install            (adds firebase-tools + @firebase/rules-unit-testing as dev dependencies)
               Java 11+ must be installed (the emulator is a JAR; `java -version`)
   Run:        cd tools && npm run test:rules      (= firebase emulators:exec --only database ... node rules.emulator.test.mjs)
*/
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { ref, get, set, update, remove, serverTimestamp } from 'firebase/database';
import { CASES, USERS } from './rules.cases.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const env = await initializeTestEnvironment({
  projectId: 'demo-chiloz-world',
  database: { rules: readFileSync(join(here, '..', 'database.rules.json'), 'utf8'), host: '127.0.0.1', port: 9000 }
});
const ts = v => (v === 'TS' ? serverTimestamp() : Array.isArray(v) ? v.map(ts) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, ts(x)])) : v);
const seed = v => (v === 'TS' ? 1790000000000 : Array.isArray(v) ? v.map(seed) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, seed(x)])) : v);
let bad = 0;
for (const c of CASES) {
  await env.clearDatabase();
  if (c.db) await env.withSecurityRulesDisabled(async ctx => { await set(ref(ctx.database(), '/'), seed(c.db)); });
  const u = USERS[c.who];
  const ctx = u ? env.authenticatedContext(u.uid, u.token) : env.unauthenticatedContext();
  const db = ctx.database(), r = ref(db, c.path);
  let op;
  if (c.op === 'read') op = get(r);
  else if (c.op === 'set') op = set(r, ts(c.value));
  else if (c.op === 'update') op = update(r, ts(c.value));
  else op = remove(r);
  let ok = true;
  try { await (c.expect === 'allow' ? assertSucceeds(op) : assertFails(op)); } catch (e) { ok = false; }
  console.log((ok ? 'PASS ' : 'FAIL ') + c.id + ' [' + c.who + '] expected ' + c.expect);
  if (!ok) bad++;
}
await env.cleanup();
console.log('\n' + (CASES.length - bad) + ' / ' + CASES.length + ' agree with the real emulator');
console.log(bad ? 'EMULATOR RULES TEST: FAIL' : 'EMULATOR RULES TEST: PASS');
process.exit(bad ? 1 : 0);
