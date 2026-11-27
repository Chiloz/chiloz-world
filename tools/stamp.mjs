/* Runs automatically before `firebase deploy` (firebase.json predeploy). Writes public/version.json so open games and
   phones notice there is a new version. The file is not committed. */
import { writeFileSync } from 'node:fs';
const v = new Date().toISOString();
writeFileSync(new URL('../public/version.json', import.meta.url), JSON.stringify({ v }) + '\n');
console.log('stamped version', v);
