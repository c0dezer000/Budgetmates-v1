import {evidence} from '../lib/evidence.mjs';
import {audit} from '../lib/quality.mjs';
const args=process.argv.slice(2);
try{
 const base=args.includes('--base')?args[args.indexOf('--base')+1]:null;
 if(base===undefined)throw Error('Provide a Git base or omit --base for a full audit.');
 const r=audit(process.cwd(),base);
 if(args.includes('--release-report')){
   r.release=evidence(process.cwd());
   if(r.blocking)r.release.qualified=false;
 }
 const count=r.items.length;
 r.items=r.items.slice(0,80);
 if(args.includes('--json'))console.log(JSON.stringify({...r,count}));
 else{
   console.log('Source review | '+r.files+' JS/TS/Dart files | '+r.entries+' JS/TS entry points | '+r.blocking+' blocking | '+(count-r.blocking)+' advisory');
   for(const x of r.items)console.log((x.advisory?'review':'check')+' '+x.type+' '+x.file+':'+x.line+' '+x.name+' — '+x.why);
   if(count>80)console.log('Showing the first 80 findings.');
   if(r.dart)console.log('Dart clone scan only. Run Dart or Flutter analyze for unused declarations.');
 }
 process.exitCode=r.blocking?1:0;
}catch(e){console.error('Source review incomplete: '+e.message);process.exitCode=2}
