import {readFileSync,existsSync,readdirSync,statSync,lstatSync,realpathSync} from 'node:fs';
import {join,relative,isAbsolute} from 'node:path';
import {execFileSync} from 'node:child_process';
import {PNG} from '../vendor/pngjs/lib/png.js';
import {config} from './adaptive-config.mjs';
export const out=root=>join(root,'.agents','out','adaptive');
export const git=(root,...args)=>execFileSync('git',args,{cwd:root,encoding:'utf8',timeout:20000,maxBuffer:32000000,stdio:['ignore','pipe','pipe']}).trimEnd();
export function head(root){return git(root,'rev-parse','HEAD')}
export function clean(root){return !git(root,'status','--porcelain','--untracked-files=normal','--','.',':(exclude).agents/out/**')}
function read(root,file){
 const rel=relative(realpathSync(root),realpathSync(file));
 if(isAbsolute(rel)||rel.startsWith('..')||!lstatSync(file).isFile()||statSync(file).size>32*1024*1024)throw Error('Invalid evidence file');
 return readFileSync(file);
}
export function lcov(text){
 const ids=new Map();let file='';
 for(const line of text.split(/\r?\n/)){
  if(line.startsWith('SF:'))file=line.slice(3);
  if(line==='end_of_record')file='';
  if(!line.startsWith('DA:'))continue;
  const m=/^DA:(\d+),(\d+)(?:,.*)?$/.exec(line);
  if(!file||!m||!Number(m[1]))throw Error('Malformed LCOV record');
  const id=file+':'+m[1];ids.set(id,ids.get(id)||Number(m[2])>0);
 }
 if(!ids.size)throw Error('No line coverage data');
 const hit=[...ids.values()].filter(Boolean).length;
 return {hit,total:ids.size,score:100*hit/ids.size};
}
export function mutationScore(report){
 const entries=Object.values(report.files??{}).flatMap(x=>x.mutants??[]);
 const totals={killed:0,survived:0,uncovered:0,incomplete:0};
 for(const x of entries){
  if(x.status==='Killed')totals.killed++;
  else if(x.status==='Survived')totals.survived++;
  else if(x.status==='NoCoverage')totals.uncovered++;
  else totals.incomplete++;
 }
 if(!entries.length)throw Error('No mutant outcomes');
 return {...totals,score:100*totals.killed/entries.length};
}
export function comparePng(a,b){
 const decode=buffer=>{
  if(buffer.length<24||buffer.readUInt32BE(16)*buffer.readUInt32BE(20)>12000000)throw Error('Invalid or oversized PNG');
  return PNG.sync.read(buffer);
 };
 const x=decode(a),y=decode(b);
 if(x.width!==y.width||x.height!==y.height)return {sizeMismatch:true,ratio:1};
 let changed=0;
 for(let i=0;i<x.data.length;i+=4)if(x.data.readUInt32LE(i)!==y.data.readUInt32LE(i))changed++;
 return {changed,ratio:changed/(x.width*x.height)};
}
function visual(root,cfg){
 const base=join(root,'.agents','visual'),current=join(out(root),'visual');
 const names=p=>existsSync(p)?readdirSync(p).filter(n=>n.endsWith('.png')).sort():[];
 const expected=names(base),actual=names(current);
 if(cfg.screens?.length&&JSON.stringify(expected)!==JSON.stringify(cfg.screens.map(x=>x.name+'.png').sort()))return ['fail','Screen list and approved baselines differ'];
 if(!expected.length)return ['missing','No approved PNG baselines'];
 if(JSON.stringify(expected)!==JSON.stringify(actual))return ['fail','Missing or extra snapshots. Expected '+expected.join(', ')];
 const bad=[];
 for(const file of expected){
  const r=comparePng(read(root,join(base,file)),read(root,join(current,file)));
  if(r.sizeMismatch||r.ratio>cfg.visualTolerance)bad.push(file+' '+(r.sizeMismatch?'resized':(100*r.ratio).toFixed(3)+'% changed'));
 }
 return [bad.length?'fail':'pass',bad.length?bad.join(', '):expected.length+' matching snapshots'];
}
export function evidence(root){
 const cfg=config(root),dir=out(root),rows=[];
 const tracked=git(root,'ls-files','-z').split('\0').filter(x=>x&&!x.startsWith('.agents/')&&!x.startsWith('.github/'));
 const ui=tracked.some(f=>/\.(tsx|jsx|svelte|vue|html|swift|xaml)$|(^|\/)lib\/.*\.dart$|(^|\/)android\/.*\.kt$/i.test(f));
 const revision=head(root);
 let sample=null;
 if(existsSync(join(dir,'sample','mutation.json'))){
   try{
     const data=JSON.parse(read(root,join(dir,'sample','mutation.json')));
     sample={file:Object.keys(data.files)[0],stale:data.commit!==revision,coverage:lcov(read(root,join(dir,'sample','lcov.info')).toString()),mutation:mutationScore(data)};
   }catch{sample={error:true}}
 }
 const required=new Set([...cfg.required,'tests','build','review','rollback',...(ui?['visual']:[])]);
 if(ui)required.add('accessibility');
 const row=(name,status,detail)=>rows.push({name,status,detail,required:required.has(name)});
 const state=clean(root);
 required.add('tree');row('tree',state?'pass':'fail',state?'Clean tracked revision':'Commit or remove pending changes before qualification');
 function measure(name,fn){
  try{
   const [status,detail]=fn();row(name,status,detail);
  }catch(e){row(name,e.code==='ENOENT'?'missing':'error',e.code==='ENOENT'?'Evidence unavailable':e.message)}
 }
 measure('visual',()=>!ui&&!required.has('visual')&&!existsSync(join(root,'.agents','visual'))?['n/a','No UI detected']:visual(root,cfg));
 measure('coverage',()=>{
  const r=lcov(read(root,join(dir,'lcov.info')).toString());
  return [r.score>=cfg.coverageMinimum?'pass':'fail',r.hit+'/'+r.total+' lines · '+r.score.toFixed(1)+'% · minimum '+cfg.coverageMinimum+'%'];
 });
 measure('mutation',()=>{
  const report=JSON.parse(read(root,join(dir,'mutation.json')));
  if(report.scope==='sample')throw Error('A sample is not a full mutation run');
  const r=mutationScore(report);
  return [r.incomplete?'error':r.score>=cfg.mutationMinimum?'pass':'fail',r.score.toFixed(1)+'% killed · '+r.survived+' survived · '+r.uncovered+' uncovered · '+r.incomplete+' incomplete'];
 });
 for(const name of ['tests','build','review','rollback','deployment','security','integration','performance','documentation','device','accessibility','dataIntegrity'])measure(name,()=>{
   const f=join(dir,name+'.json');
   if(!existsSync(f)&&!required.has(name))return ['n/a','Optional'];
   const proof=JSON.parse(read(root,f));
   if(proof.commit!==revision)return ['stale','Different revision'];
   if(typeof proof.reference!=='string'||!proof.reference.trim())return ['error','Missing evidence reference'];
   return [proof.passed===true?'pass':'fail',proof.reference.slice(0,180)];
 });
 for(const r of rows.filter(x=>['visual','coverage','mutation'].includes(x.name))){
  if(r.status!=='pass')continue;
  try{
   const index=JSON.parse(read(root,join(dir,'manifest.json')));
   const files=r.name==='visual'?readdirSync(join(dir,'visual')).filter(x=>x.endsWith('.png')).map(n=>'visual/'+n):[r.name==='coverage'?'lcov.info':'mutation.json'];
   if(index.commit!==revision||files.some(f=>index.files?.[f]!==digest(read(root,join(dir,f)))))throw Error();
  }catch{r.status='stale';r.detail+=' · missing or stale revision manifest'}
 }
 return {revision,ui,rows,sample,qualified:rows.every(r=>r.required?r.status==='pass':!['fail','error','stale'].includes(r.status))};
}
import {createHash} from 'node:crypto';
export const digest=buf=>createHash('sha256').update(buf).digest('hex');
