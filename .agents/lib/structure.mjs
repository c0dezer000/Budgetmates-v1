// Parse only. Project source and Babel configuration are never evaluated.
import babel from '../vendor/babel/parser.cjs';
import {createHash} from 'node:crypto';
import {posix} from 'node:path';
import {matchesAny} from './glob.mjs';

const hash=x=>createHash('sha256').update(JSON.stringify(x)).digest('hex');
const operators={'<':'<=','>':'>=','<=':'<','>=':'>','===':'!==','!==':'===','+':'-','-':'+','&&':'||','||':'&&'};
export function inspect(file,src){
 const tree=babel.babelParse(src,file,true);
 const functions=[],imports=[],mutants=[];
 const edge=(n,s)=>{if(typeof s==='string')imports.push({name:s,line:n.loc.start.line})};
 babel.traverse(tree,{
  ImportDeclaration({node:n}){edge(n,n.source.value)},
  ExportNamedDeclaration({node:n}){edge(n,n.source?.value)},
  ExportAllDeclaration({node:n}){edge(n,n.source?.value)},
  CallExpression({node:n}){if(n.callee.type==='Import'||n.callee.name==='require')edge(n,n.arguments[0]?.value)},
  'BinaryExpression|LogicalExpression'({node:n}){
    const op=operators[n.operator];if(!op)return;
    const gap=src.slice(n.left.end,n.right.start);
    if(!gap.includes('/*')&&!gap.includes('//')&&gap.includes(n.operator))mutants.push({at:n.left.end+gap.indexOf(n.operator),op:n.operator,replace:op,line:n.loc.start.line});
  },
  Function(p){
    const n=p.node;
    const name=n.id?.name??n.key?.name??p.parent.id?.name??p.parent.key?.name;
    if(!name||!n.body||name==='constructor')return;
    const locals=new Map(), bound=new Map();
    let nodes=0;
    p.traverse({Identifier(q){
      if(!q.isReferencedIdentifier()&&!q.isBindingIdentifier())return;
      const b=q.scope.getBinding(q.node.name);
      if(!b||b.identifier.start<n.start||b.identifier.end>n.end)return;
      if(!locals.has(b))locals.set(b,locals.size);
      bound.set(q.node,locals.get(b));
    }});
    function encode(a){
      if(!a)return null;
      if(Array.isArray(a))return a.map(encode);
      nodes++;
      const attributes=Object.keys(a).filter(k=>!['type','loc','start','end','extra'].includes(k)&&a[k]!=null&&['string','number','boolean'].includes(typeof a[k])).sort().map(k=>[k,k==='name'&&bound.has(a)?['local',bound.get(a)]:a[k]]);
      return [a.type,attributes,...(babel.types.VISITOR_KEYS[a.type]??[]).map(k=>[k,encode(a[k])])];
    }
    const shape=encode(n.body);
    if(nodes>=8)functions.push({file,name,line:n.loc.start.line,key:hash([n.async??false,n.generator??false,encode(n.params),shape])});
  }
 });
 return {functions,imports,mutants};
}
export function structure(files,cfg,cache=new Map()){
 const seen=new Map(),items=[],edges=new Map(),parsed=[],errors=[];
 for(const [file,src] of [...files].sort(([a],[b])=>a.localeCompare(b))){
  if(file.endsWith('.dart')){
    for(const m of src.matchAll(/^\s*(?:import|export|part)\s+['"]([^'"]+)['"]/gm)){
      const spec=m[1];
      const alias=Object.entries(cfg.aliases??{}).sort(([a],[b])=>b.length-a.length).find(([a])=>spec.startsWith(a));
      const dest=alias?posix.normalize(alias[1]+spec.slice(alias[0].length)):spec.includes(':')?spec:posix.join(posix.dirname(file),spec);
      if(files.has(dest)){if(!edges.has(file))edges.set(file,new Set());edges.get(file).add(dest)}
      for(const rule of cfg.boundaries??[])if(matchesAny(file,rule.from)&&matchesAny(dest,rule.deny))
        items.push({type:'boundary',file,line:src.slice(0,m.index).split('\n').length,name:rule.name,why:'Forbidden Dart dependency on '+dest,advisory:false});
    }
    continue;
  }
  const key='ast:'+file+':'+hash(src);
  let data=cache.get(key);
  if(!data){
    try{data=inspect(file,src)}catch(e){data={error:String(e.message).split('\n')[0].slice(0,160)}}
    cache.set(key,data);
  }
  if(data.error){
    errors.push(file);items.push({file,line:1,name:'parser',type:'syntax',why:data.error,advisory:false});continue;
  }
  parsed.push(file);
  if(!/(^|\/)(tests?|fixtures|__tests__)\/|\.(test|spec)\./.test(file))for(const f of data.functions){
    const other=seen.get(f.key);
    if(other)items.push({type:'AST match',file,line:f.line,name:f.name,why:'Same syntax after local renaming as '+other.file+':'+other.line+' '+other.name,advisory:true});
    else seen.set(f.key,f);
  }
  for(const imp of data.imports){
    let dest=imp.name;
    const alias=Object.entries(cfg.aliases??{}).sort(([a],[b])=>b.length-a.length).find(([a])=>dest.startsWith(a));
    if(dest.startsWith('.'))dest=posix.normalize(posix.join(posix.dirname(file),dest));
    else if(alias)dest=posix.normalize(alias[1]+dest.slice(alias[0].length));
    else dest='npm:'+dest;
    const stem=dest.replace(/\.[cm]?jsx?$/,'');
    const target=[dest,...['.ts','.tsx','.js','.jsx','.mjs','.cjs','.mts','.cts'].flatMap(e=>[stem+e,stem+'/index'+e])].find(f=>files.has(f));
    if(target){if(!edges.has(file))edges.set(file,new Set());edges.get(file).add(target)}
    for(const rule of cfg.boundaries??[])if(matchesAny(file,rule.from)&&matchesAny(target??dest,rule.deny))
      items.push({type:'boundary',file,line:imp.line,name:rule.name,why:'Forbidden dependency on '+(target??dest),advisory:false});
  }
 }
 const done=new Set(),active=new Set();
 function visit(f){
   if(done.has(f))return;
   active.add(f);
   for(const dest of edges.get(f)??[]){
     if(active.has(dest))items.push({type:'cycle',file:f,line:1,name:dest,why:'Circular dependency through '+dest,advisory:!cfg.blockCycles});
     else visit(dest);
   }
   active.delete(f);done.add(f);
 }
 for(const f of edges.keys())visit(f);
 return {items,parsed:parsed.length,errors};
}
