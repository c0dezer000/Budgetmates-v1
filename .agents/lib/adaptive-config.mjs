import {readFileSync,existsSync} from 'node:fs';
import {join} from 'node:path';
export function config(root){
 const file=join(root,'.agents','adaptive.json');
 const c=JSON.parse(readFileSync(existsSync(file)?file:new URL('../adaptive.json',import.meta.url),'utf8'));
 const strings=a=>Array.isArray(a)&&a.length&&a.every(v=>typeof v==='string'&&v.trim());
 const within=(n,lo,hi)=>Number.isFinite(n)&&n>=lo&&n<=hi;
 if(Object.keys(c).some(k=>!['schema','boundaries','aliases','blockCycles','coverageMinimum','mutationMinimum','visualTolerance','required','budget','screens'].includes(k))||c.schema!==1||!Array.isArray(c.boundaries)||!c.boundaries.every(b=>typeof b.name==='string'&&b.name.trim()&&strings(b.from)&&strings(b.deny))||
 !c.aliases||Array.isArray(c.aliases)||typeof c.aliases!=='object'||!Object.entries(c.aliases).every(([k,v])=>k&&typeof v==='string')||
 typeof c.blockCycles!=='boolean'||!within(c.coverageMinimum,0,100)||!within(c.mutationMinimum,0,100)||!within(c.visualTolerance,0,1)||
 !strings(c.required)||!c.required.every(x=>['tests','build','review','rollback','coverage','mutation','visual','deployment','security','integration','performance','documentation','device','accessibility','dataIntegrity'].includes(x))||
 !Number.isInteger(c.budget?.contextChars)||!within(c.budget.contextChars,1000,30000)||
 ![c.budget.tokensPerTask,c.budget.usdPerTask].every(n=>n===null||Number.isFinite(n)&&n>0))throw Error('Invalid .agents/adaptive.json. Check schema, boundaries, requirements and thresholds.');
 return c;
}
