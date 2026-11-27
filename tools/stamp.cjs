/* Runs automatically before `firebase deploy` (firebase.json predeploy). Writes public/version.json so open games and
   phones notice there is a new version. The file is not committed.
   CommonJS on purpose: the standalone firebase binary runs this through require(), which cannot load ES modules. */
const { writeFileSync } = require('fs');
const { join } = require('path');
const v = new Date().toISOString();
writeFileSync(join(__dirname, '..', 'public', 'version.json'), JSON.stringify({ v }) + '\n');
console.log('stamped version', v);
