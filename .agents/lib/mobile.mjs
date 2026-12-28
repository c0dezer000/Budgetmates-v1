// Recompute from the checkout every time. Full package sweep includes all dependents.
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
const skip=new Set('.git .agents .claude .codex .dart_tool node_modules vendor build dist out coverage .gradle .pub-cache Pods .symlinks .next .venv'.split(' '));
export const strict=p=>p.profile==='mobile-finance-v1';
export function discover(root){
 const packages=[],schemas=[];
 function visit(rel){
  const has=n=>existsSync(join(root,rel,n));
  const read=n=>readFileSync(join(root,rel,n),'utf8');
  if(has('pubspec.yaml')){
   const text=read('pubspec.yaml');
   const flutter=/^\s*sdk:\s*flutter\b/m.test(text);
   packages.push({dir:rel,kind:flutter?'flutter':'dart',app:flutter&&(has('lib/main.dart')||has('android')||has('ios')),integration:has('integration_test'),lock:has('pubspec.lock')});
  }
  if(has('package.json')){
   let pkg;
   try{pkg=JSON.parse(read('package.json'))}catch{pkg={scripts:{},invalid:true}}
   const deps={...pkg.dependencies,...pkg.devDependencies};
   const lock=['pnpm-lock.yaml','yarn.lock','package-lock.json'].find(has);
   packages.push({dir:rel,kind:deps['@nestjs/core']?'nest':'node',scripts:pkg.scripts??{},lock,workspace:!!pkg.workspaces||has('pnpm-workspace.yaml'),deps:Object.keys(deps)});
  }
  if(has('schema.prisma')) schemas.push(rel==='.'?'schema.prisma':rel+'/schema.prisma');
  for(const e of readdirSync(join(root,rel),{withFileTypes:true}))if(e.isDirectory()&&!skip.has(e.name)&&!e.name.startsWith('.'))visit(rel==='.'?e.name:rel+'/'+e.name);
 }
 visit('.');
 return {packages,schemas};
}
export function resolvePlan(root,p){
 const {packages,schemas}=discover(root);
 const checks=[],errors=[];
 const add=(dir,name,cmd,args,ciOnly=false)=>checks.push({name:dir+':'+name,dir,cmd,args,ciOnly,required:true,timeoutMin:20});
 const mobile=packages.filter(x=>['flutter','dart'].includes(x.kind));
 if(p.profile&&!strict(p))errors.push('Unknown workflow profile '+p.profile);
 for(const {dir,kind,app,integration} of mobile){
  add(dir,'restore',kind,['pub','get']);
  const dirs=['lib','test','integration_test','bin','tool'].filter(n=>existsSync(join(root,dir,n)));
  if(!dirs.length)errors.push('No Dart source folders in '+dir);
  add(dir,'format','dart',['format','--output=none','--set-exit-if-changed',...dirs]);
  add(dir,'analyze',kind,['analyze',...(strict(p)?['--fatal-infos','--fatal-warnings']:[])]);
  add(dir,'test',kind,['test']);
  if(app&&strict(p)){
   add(dir,'android',kind,['build','apk','--debug'],true);
   if(!integration)errors.push('Missing integration_test in '+dir);
  }
 }
 if(strict(p)){
  if(!mobile.some(m=>m.app&&m.dir==='apps/mobile')) errors.push('Missing Flutter application');
  const nodes=packages.filter(x=>x.scripts);
  for(const required of ['apps/api','packages/financial-engine'])if(!nodes.some(n=>n.dir===required))errors.push('Missing package '+required);
  if(!schemas.includes('database/prisma/schema.prisma'))errors.push('Missing Prisma schema');
  const tasks=[];
  if(!p.reviews?.byPath?.some(x=>x.context==='review/financial'))errors.push('Financial review rule missing: reapply profile');
  if(!p.engines?.uiPaths?.includes('**/*.dart'))errors.push('Mobile UI routing missing: reapply profile');
  if(!nodes.some(x=>x.dir==='.'&&x.deps.includes('prisma')&&x.lock))errors.push('Use a root lockfile and root Prisma CLI dependency');
  for(const key of ['mobile-android','mobile-ios'])if(!p.workflow?.requiredChecks?.includes(key))errors.push('Missing required CI '+key);
  for(const {dir,scripts,kind} of nodes){
   const base=nodes.filter(n=>n.dir===dir||n.workspace&&(n.dir==='.'||dir.startsWith(n.dir+'/'))).sort((a,b)=>b.dir.length-a.dir.length).find(n=>n.lock);
   const pm=base?.lock==='pnpm-lock.yaml'?'pnpm':base?.lock==='yarn.lock'?'yarn':'npm';
   if(base?.dir===dir&&dir!=='.')add(dir,'install',pm,pm==='npm'?['ci']:['install','--frozen-lockfile'],true);
   const required=kind==='nest'||['apps/api','packages/financial-engine'].includes(dir);
   if(required&&!base)errors.push('Missing lockfile for '+dir);
   if(required&&existsSync(join(root,dir,'tsconfig.json'))){
     const compiler=join(root,base?.dir??dir,'node_modules','typescript','bin','tsc');
     const own=join(root,dir,'node_modules','typescript','bin','tsc');
     tasks.push([dir,'unused-typescript','node',[existsSync(own)?own:compiler,'--noEmit','--noUnusedLocals','--noUnusedParameters','-p','.'],false]);
   }
   const keys=['lint','typecheck','test','build'];
   if(dir==='apps/api')keys.push('test:integration');
   for(const key of keys){
    if(dir==='.'&&p.workflow?.checks?.some?.(c=>c.run==='npm run '+key||key==='test'&&c.run==='npm test'))continue;
    if(!scripts[key]?.trim()){if(required||key==='test'&&dir!=='.')errors.push(dir+' missing '+key);continue}
    tasks.push([dir,key,pm,['run',key],['build','test:integration'].includes(key)]);
   }
  }
  for(const file of schemas)add('.','schema:'+file,'node',['node_modules/prisma/build/index.js','validate','--schema',file]);
  for(const task of tasks)add(...task);
  if(!Array.isArray(p.workflow?.checks)||!p.workflow.checks.length)errors.push('No saved checks. Apply the profile or fit the workflow.');
 }
 return {packages,schemas,checks,errors};
}
export function activate(p){
 if(p.profile&&!strict(p))throw Error('Existing profile needs manual migration.');
 p.profile='mobile-finance-v1';
 const ui=['**/*.dart'],finance=['packages/financial-engine/**','**/ledger/**','**/ledger.*'],db=['**/*.prisma','**/migrations/**','**/ledger.*','**/ledger/**'],privacy=['**/sharing/**','**/permissions/**','**/disclosure/**','**/shared-finance/**'],release=['infra/**','infrastructure/**','.github/workflows/**'];
 const union=(a,b)=>[...new Set([...(a??[]),...b])];
 const add=(list,key,name,paths)=>{
  const item=list.find(x=>x[key]===name);
  if(item)item.paths=union(item.paths,paths);else list.push({[key]:name,paths});
 };
 add(p.minimumClass,'class','standard',ui);
 add(p.minimumClass,'class','major',[...finance,...db,...privacy,...release]);
 for(const [key,paths] of Object.entries({design:ui,financial:finance,db,privacy,security:privacy,release}))add(p.reviews.byPath,'context','review/'+key,paths);
 p.engines.uiPaths=union(p.engines.uiPaths,ui);
 p.engines.reviewOnOtherEngine=true;
 p.codeOwners=union(p.codeOwners,['/infra/','/infrastructure/','/database/prisma/','/packages/financial-engine/','/.github/workflows/']);
 p.workflow??={};
 p.workflow.checks??=[];
 if(!p.workflow.checks.length)p.workflow.checks.push({name:'Validate profile',run:'node .agents/bin/checks.mjs --validate'});
 p.workflow.requiredChecks=union(p.workflow.requiredChecks,['mobile-android','mobile-ios']);
 return p;
}
export function independent(required,statuses,sha,labels){
 const names=labels.map(x=>x.name??x).filter(x=>/^owner:(claude|codex|opencode|local)$/.test(x));
 return required.every(c=>{
  const s=statuses.find(x=>x.context===c);
  const engine=s?.description?.match(/^independent:(claude|codex|opencode|local) /)?.[1];
  return names.length===1&&engine&&names[0]!=='owner:'+engine&&s.sha===sha&&s.state==='success';
 });
}
