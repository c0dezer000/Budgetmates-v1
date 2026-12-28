// Only invoked explicitly from a trusted checkout. Temporary folders isolate edits, not execution.
import {mkdtempSync,rmSync,readFileSync,writeFileSync,mkdirSync,lstatSync,existsSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,dirname} from 'node:path';
import {spawnSync} from 'node:child_process';
import {inspect} from './structure.mjs';
import {git,head,out,clean,digest,lcov} from './evidence.mjs';
function save(root,name,data){
 const f=join(out(root),name);mkdirSync(dirname(f),{recursive:true});
 writeFileSync(f,data);
}
export function stamp(root,names){
 const file=join(out(root),'manifest.json'),commit=head(root);
 if(!clean(root))throw Error('Only stamp evidence from a clean checkout');
 const prior=existsSync(file)?JSON.parse(readFileSync(file,'utf8')):null;
 const files=prior?.commit===commit?prior.files:{};
 for(const name of names){
   if(!/^(?:lcov\.info|mutation\.json|visual\/[\w.-]+\.png)$/.test(name))throw Error('Unsupported evidence name '+name);
   files[name]=digest(readFileSync(join(out(root),name)));
 }
 save(root,'manifest.json',JSON.stringify({commit,files},null,2));
}
export function experiment(root,source,test,limit=10){
 if(!clean(root))throw Error('Use a clean committed checkout for experiments.');
 if(!Number.isInteger(limit)||limit<1||limit>50)throw Error('Mutation limit must be 1 through 50');
 const rev=head(root);
 const files=git(root,'ls-files','-z').split('\0').filter(f=>f&&!/(^|\/)\./.test(f)&&/\.(?:[cm]?js|json)$/.test(f)&&!/(^|\/)(node_modules|dist|build|coverage|vendor)\//.test(f));
 if(!files.includes(source)||!files.includes(test)||source===test||![source,test].every(f=>/^[\w./ -]+\.[cm]?js$/.test(f)&&!f.startsWith('-')))throw Error('Choose distinct tracked JavaScript source and test files.');
 const data=new Map();let size=0;
 for(const file of files){
   const f=join(root,file),st=lstatSync(f);
   if(!st.isFile())continue;
   if((size+=st.size)>32000000)throw Error('Use external test reports for projects over 32 MB');
   data.set(file,readFileSync(f));
 }
 if(!data.has(source)||!data.has(test))throw Error('Expected regular files');
 const original=data.get(source).toString();
 const mutations=inspect(source,original).mutants.slice(0,limit);
 if(!mutations.length)throw Error('No supported mutation sites in this file');
 function run(code,report=false){
   const dir=mkdtempSync(join(tmpdir(),'aiw-test-'));
   try{
     for(const [name,bytes] of data){
       const to=join(dir,name);mkdirSync(dirname(to),{recursive:true});writeFileSync(to,name===source?code:bytes);
     }
     const args=['--test','--test-reporter=tap',...(report?['--test-reporter-destination=stdout','--experimental-test-coverage','--test-coverage-include='+source,'--test-reporter=lcov','--test-reporter-destination=report.info']:[]),test];
     const r=spawnSync(process.execPath,args,{cwd:dir,encoding:'utf8',timeout:20000,maxBuffer:2000000,env:{PATH:process.env.PATH,SystemRoot:process.env.SystemRoot,TEMP:dir,TMP:dir,HOME:dir,CI:'true'}});
     if(report){
       if(r.status!==0||!/# pass [1-9]/.test(r.stdout))throw Error('Baseline failed or no tests passed. Use Node 24 and a dependency-free Node test. '+String(r.stderr||r.stdout).slice(-240));
       const text=readFileSync(join(dir,'report.info'),'utf8');lcov(text);return text;
     }
     if(r.error||r.signal)return 'RuntimeError';
     if(r.status===0&&/# pass [1-9]/.test(r.stdout))return 'Survived';
     return r.status===1&&/ERR_ASSERTION/.test(r.stdout)?'Killed':'RuntimeError';
   }finally{rmSync(dir,{recursive:true,force:true})}
 }
 const coverage=run(original,true);
 const mutants=mutations.map(m=>({...m,status:run(original.slice(0,m.at)+m.replace+original.slice(m.at+m.op.length))}));
 if(head(root)!==rev||!clean(root))throw Error('Revision changed during testing.');
 save(root,'sample/lcov.info',coverage);
 save(root,'sample/mutation.json',JSON.stringify({commit:rev,files:{[source]:{mutants}},test,scope:'sample'},null,2));

 return {source,test,mutants,coverage:lcov(coverage)};
}
