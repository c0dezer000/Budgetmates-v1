import {structure} from './structure.mjs';
import {config as settings} from './adaptive-config.mjs';
// Compare findings, not just touched filenames: removing the last caller can orphan an unchanged file.
import {spawnSync} from 'node:child_process';
import {readFileSync,existsSync,lstatSync} from 'node:fs';
import {join} from 'node:path';
import {createHash} from 'node:crypto';
import {analyze,stripCode} from './codegraph.mjs';
import {matchesAny} from './glob.mjs';

const isCode=f=>/\.(?:[cm]?[jt]sx?|dart)$/.test(f)&&!/(?:^|\/)(?:\.[^/]+|node_modules|vendor|coverage|dist|build|out|Pods|generated|test-results|playwright-report)\/|\.(?:d\.ts|g\.dart|freezed\.dart|min\.js|generated\.\w+)$/.test(f);
const fixture=f=>/(^|\/)(?:tests?|__tests__|fixtures|integration_test|e2e)\/|[._](test|spec)\./.test(f);
const digest=text=>createHash('sha256').update(text).digest('hex');
const split=z=>z.split('\0').filter(Boolean);
function git(root,args,input){
 const r=spawnSync('git',args,{cwd:root,input,timeout:30000,maxBuffer:64*1024*1024});
 if(r.status!==0)throw Error('Cannot read Git source snapshot: '+(r.error?.message||String(r.stderr).slice(0,180)));
 return r.stdout;
}
function sources(root,base,ignore){
 const keep=f=>isCode(f)&&!matchesAny(f,ignore);
 const now=new Map(),before=new Map();
 const tracked=split(git(root,['ls-files','-z','--cached','--others','--exclude-standard']).toString());
 let size=0;
 for(const f of new Set(tracked.filter(keep))){
   const path=join(root,f);
   if(!existsSync(path))continue;
   const st=lstatSync(path);
   if(!st.isFile())continue;
   size+=st.size;
   if(size>48*1024*1024||st.size>2*1024*1024)throw Error('Source budget exceeded. Exclude generated sources explicitly in .agents/guards.json.');
   now.set(f,readFileSync(path,'utf8'));
 }
 if(base){
   if(!/^[a-zA-Z0-9_][a-zA-Z0-9_./-]*$/.test(base))throw Error('Invalid comparison ref');
   const commit=git(root,['merge-base',base,'HEAD']).toString().trim();
   const entries=split(git(root,['ls-tree','-rz',commit]).toString()).map(x=>/^100\d+ blob ([0-9a-f]+)\t([\s\S]+)$/.exec(x)).filter(m=>m&&keep(m[2]));
   const changed=new Set(split(git(root,['diff','--no-renames','--name-only','-z',commit,'--']).toString()));
   const read=[];
   for(const [,id,f] of entries){
     if(now.has(f)&&!changed.has(f))before.set(f,now.get(f));
     else read.push([id,f]);
   }
   if(read.length){
     const data=git(root,['cat-file','--batch'],Buffer.from(read.map(x=>x[0]+'\n').join('')));
     let p=0;
     for(const [id,f] of read){
       const end=data.indexOf(10,p);
       const [hash,type,n]=data.toString('utf8',p,end).split(' ');
       if(hash!==id||type!=='blob'||!Number.isInteger(+n)||+n>2097152)throw Error('Invalid or oversized base file '+f);
       p=end+1;before.set(f,data.toString('utf8',p,p+Number(n)));p+=Number(n)+1;
     }
   }
 }
 return {now,before};
}

// Conservative lexical fingerprints. Preserve strings, constants, member names and operators.
function definitions(file,src){
 if(fixture(file))return [];
 const masked=stripCode(src);
 const decl=/^[ \t]*(?:(?:export|default|static|async|public|private|protected|override|abstract)\s+)*(?:(?:function\s+|(?:const|let|final|var)\s+)([\w$]+)\s*(?:=\s*(?:async\s*)?)?|(?:[\w$<>?,.]+\s+)?([\w$]+)\s*)\(([^(){};]*)\)\s*(?::\s*[\w$<>.\[\]| ?]+)?\s*(?:async\s*)?(?:=>\s*)?\{/gm;
 const result=[];
 for(const m of masked.matchAll(decl)){
   const name=m[1]||m[2];
   if(/^(if|for|while|catch|with|switch|constructor|do|else|try)$/.test(name))continue;
   let j=m.index+m[0].length,depth=1;
   const start=j;
   for(;depth&&j<masked.length&&j-start<32000;j++)depth+=masked[j]==='{'?1:masked[j]==='}'?-1:0;
   if(depth)continue;
   const body=src.slice(start,j-1);
   const tokens=body.match(/"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|`(?:\\.|[^`\\])*`|\/\/[^\n]*|\/\*[\s\S]*?\*\/|[\w$]+|===|!==|=>|\+\+|--|&&|\|\||\?\?|\S/g)??[];
   const code=tokens.filter(x=>!x.startsWith('//')&&!x.startsWith('/*'));
   if(code.length<20||!code.includes('return')&&!code.includes('await')&&!code.includes('throw'))continue;
   const params=m[3].trim().split(',').map(x=>x.trim()).filter(Boolean);
   const key=digest(JSON.stringify([file.endsWith('.dart')?'dart':'js',params,code]));
   const purpose=name.replace(/^_+/,'').replace(/^(?:calculate|compute|get|derive|determine)(?=[A-Z_])/,'').replaceAll('_','').toLowerCase();
   const ids=new Map();
   const shape=code.map((v,i)=>{
     if(!/^[a-zA-Z_$][\w$]*$/.test(v)||['return','throw','await','true','false','if','else','null','const','let','final','var','new'].includes(v)||code[i-1]==='.'||code[i+1]==='(')return v;
     if(!ids.has(v))ids.set(v,'#'+ids.size);
     return ids.get(v);
   });
   const normalized=digest(JSON.stringify([params.length,shape]));
   result.push({file,line:masked.slice(0,m.index).split('\n').length,name,key,purpose,normalized});
 }
 return result;
}
function findings(root,files,cfg,cache){
 const js=new Map([...files].filter(([f])=>!f.endsWith('.dart')));
 const graph=analyze(root,{sources:js,entries:[...(cfg.entries??[]),'**/src/main.*','**/test/**','**/tests/**']});
 const items=[],seen=new Map(),jobs=new Map(),patterns=new Map();
 const add=(type,x,why,advisory=false)=>items.push({type,file:x.file,line:x.line||1,name:x.name||x.spec||'file',why,advisory});
 for(const x of graph.unusedFiles)add('unreachable',x,'No entry path found',!graph.entries.length);
 for(const x of graph.unusedFunctions)add('unused',x,'No local use found');
 for(const x of graph.unusedExports)if(!cfg.ignoreExports?.includes(x.name))add('unused export',x,'No reachable consumer found');
 for(const x of graph.unresolved)add('import',x,'Unresolved relative import',fixture(x.file)&&/(^|\/)(dist|build)\//.test(x.spec));
 for(const [file,src] of [...files].sort(([a],[b])=>a.localeCompare(b))){
   const id=file+'|'+digest(src);
   if(!cache.has(id))cache.set(id,definitions(file,src));
   for(const d of cache.get(id)){
     const original=seen.get(d.key),similar=jobs.get(d.purpose);
     const where=x=>x.file+':'+x.line+' '+x.name;
     if(original)add('duplicate',d,'Same parameters and body as '+where(original));
     else if(patterns.has(d.normalized))add('similar',d,'Compare renamed logic with '+where(patterns.get(d.normalized)),true);
     else if(similar&&d.purpose.length>=7&&similar.file!==file)add('purpose',d,'Compare behavior with '+where(similar),true);
     if(!patterns.has(d.normalized))patterns.set(d.normalized,d);
     if(!original)seen.set(d.key,d);
     if(!similar)jobs.set(d.purpose,d);
   }
 }
 const ast=structure(files,cfg.adaptive,cache);
 const marked=new Set(items.filter(x=>['duplicate','similar'].includes(x.type)).map(x=>x.file+':'+x.line));
 for(const x of ast.items)if(x.type!=='AST match'||!marked.has(x.file+':'+x.line))items.push(x);
 return {items,entries:graph.entries.length,parsed:ast.parsed};
}
export function audit(root,base=null){
 const config=join(root,'.agents','guards.json');
 const cfg=existsSync(config)?JSON.parse(readFileSync(config,'utf8')):{};
 cfg.adaptive=settings(root);
 const {now,before}=sources(root,base,cfg.ignore??[]);
 const cache=new Map();
 const result=findings(root,now,cfg,cache);
 const prior=new Map();
 const key=x=>JSON.stringify([x.type,x.file,x.name,x.advisory,x.type==='duplicate'?x.why.replace(/:\d+ /,': '):'']);
 if(base)for(const x of findings(root,before,cfg,cache).items)prior.set(key(x),(prior.get(key(x))||0)+1);
 const items=result.items.filter(x=>{
   const k=key(x);
   if(!prior.get(k))return true;
   prior.set(k,prior.get(k)-1);return false;
 });
 const dart=[...now.keys()].filter(f=>f.endsWith('.dart')).length;
 return {base,parsed:result.parsed,files:now.size,dart,entries:result.entries,blocking:items.filter(x=>!x.advisory).length,items};
}
