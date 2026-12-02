const v=require('gltf-validator'),fs=require('fs'),path=require('path');
function walk(d){return fs.readdirSync(d,{withFileTypes:true}).flatMap(e=>e.isDirectory()?walk(path.join(d,e.name)):[path.join(d,e.name)]);}
const root='/home/claude/JOKACHI_TOWER_ASSET';
const files=walk(root).filter(f=>f.endsWith('.glb')).sort();
(async()=>{const out=[];let bad=0;
for(const f of files){const b=fs.readFileSync(f);const r=await v.validateBytes(new Uint8Array(b),{uri:f,maxIssues:50});
 const i=r.issues;out.push({file:path.relative(root,f),errors:i.numErrors,warnings:i.numWarnings,infos:i.numInfos,hints:i.numHints,
  msgs:i.messages.filter(m=>m.severity<=1).map(m=>m.code+': '+m.message).slice(0,4)});if(i.numErrors)bad++;}
fs.writeFileSync('/home/claude/validator_results.json',JSON.stringify(out,null,1));
console.log('files',files.length,'with errors',bad);
const w=out.filter(o=>o.warnings||o.errors);console.log('with warnings/errors',w.length);w.slice(0,8).forEach(o=>console.log(o.file,o.errors,o.warnings,o.msgs));})();
