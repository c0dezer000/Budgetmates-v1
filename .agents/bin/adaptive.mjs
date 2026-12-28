import {readdirSync} from 'node:fs';
import {join} from 'node:path';
import {evidence,out} from '../lib/evidence.mjs';
import {capture} from '../lib/capture.mjs';
import {experiment,stamp} from '../lib/experiments.mjs';
import {audit} from '../lib/quality.mjs';
const [action,...args]=process.argv.slice(2),root=process.cwd();
try{
 if(action==='capture'){
   await capture(root,args[0]);
   const result=evidence(root).rows.find(x=>x.name==='visual');
   console.log(JSON.stringify(result));
   if(result.status!=='pass')process.exitCode=1;
 }else if(action==='sample'){
   const r=experiment(root,args[0],args[1],Number(args[2]??10));
   console.log(JSON.stringify(r,null,2));
   if(r.mutants.some(x=>x.status!=='Killed'))process.exitCode=1;
 }else if(action==='stamp'){
   if(!args.length)throw Error('Name freshly produced evidence: visual, coverage or mutation');
   const files=args.flatMap(x=>x==='visual'?readdirSync(join(out(root),'visual')).filter(f=>f.endsWith('.png')).map(f=>'visual/'+f):[x==='coverage'?'lcov.info':x==='mutation'?'mutation.json':'invalid']);
   if(!files.length)throw Error('No candidate files');
   stamp(root,files);console.log('Recorded current revision and evidence digests.');
 }else if(action==='visual'){
   const row=evidence(root).rows.find(x=>x.name==='visual');
   console.log(JSON.stringify(row));if(row.status!=='pass')process.exitCode=1;
 }else if(action==='release'||action==='check'){
   const report=evidence(root);
   if(action==='release'){
     const r=audit(root);
     report.sourceFindings=r.blocking;
     report.qualified=report.qualified&&!r.blocking;
   }
   console.log(JSON.stringify(report,null,2));
   if(action==='release'?!report.qualified:report.rows.some(x=>['fail','error','stale'].includes(x.status)))process.exitCode=1;
 }else throw Error('Use capture, visual, sample, stamp, check or release.');
}catch(e){console.error(e.message);process.exitCode=2}
