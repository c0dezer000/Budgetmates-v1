import {mkdirSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {createRequire} from 'node:module';
import {out,clean,head} from './evidence.mjs';
import {stamp} from './experiments.mjs';
import {config} from './adaptive-config.mjs';

export function planCapture(screens,origin){
 const root=new URL(origin);
 if(!['localhost','127.0.0.1','[::1]'].includes(root.hostname)||!['http:','https:'].includes(root.protocol)||root.username||root.password)throw Error('Use a local app URL without credentials');
 if(!Array.isArray(screens)||!screens.length||screens.length>40)throw Error('Configure 1 to 40 screens in adaptive.json');
 const seen=new Set();
 return screens.map(s=>{
   const url=new URL(s.path??'/',root);
   if(!/^[a-zA-Z0-9_-]+$/.test(s.name)||seen.has(s.name)||url.origin!==root.origin||url.username||url.password)throw Error('Invalid screen name, duplicate or nonlocal route');
   seen.add(s.name);
   if(![s.width,s.height].every(x=>Number.isInteger(x)&&x>=240&&x<=2400))throw Error('Supply integer viewport dimensions from 240 to 2400');
   const steps=s.steps??[];
   if(!Array.isArray(steps)||steps.length>15||steps.some(t=>!t||!['click','fill','expect'].includes(t.action)||
     typeof t.selector!=='string'||!t.selector.trim()||t.selector.length>256||
     (t.action==='fill'&&(typeof t.value!=='string'||t.value.length>500))))throw Error('Invalid screen steps');
   return {...s,steps,url:url.href};
 });
}
export async function capture(root,origin){
 const screens=planCapture(config(root).screens,origin);
 if(!clean(root))throw Error('Capture a clean revision');
 const revision=head(root);
 const require=createRequire(join(root,'package.json'));
 let toolkit;
 try{toolkit=require('playwright')}catch{try{toolkit=require('@playwright/test')}catch{throw Error('Install Playwright and Chromium in this project first. External PNG results also work.');}}
 const browser=await toolkit.chromium.launch({headless:true});
 const shots=[];
 try{
   for(const s of screens){
     const page=await browser.newPage({viewport:{width:s.width,height:s.height},colorScheme:s.theme==='dark'?'dark':'light',reducedMotion:'reduce',deviceScaleFactor:1,serviceWorkers:'block'});
     await page.route('**/*',r=>new URL(r.request().url()).origin===new URL(origin).origin?r.continue():r.abort());
     const response=await page.goto(s.url,{waitUntil:'load',timeout:20000});
     if(!response?.ok())throw Error('Page not ready for '+s.name);
     if(s.ready)await page.locator(s.ready).first().waitFor({state:'visible',timeout:10000});
     for(const step of s.steps){
       const target=page.locator(step.selector);
       if(step.action==='click')await target.click({timeout:5000});
       if(step.action==='fill')await target.fill(step.value,{timeout:5000});
       if(step.action==='expect')await target.waitFor({state:'visible',timeout:5000});
       if(new URL(page.url()).origin!==new URL(origin).origin)throw Error('Unexpected screen navigation');
     }
     await page.evaluate(()=>document.fonts.ready);
     const issues=await page.evaluate(()=>{
       const controls=[...document.querySelectorAll('button,input,textarea,select,a[href],[role=button]')].filter(e=>e.getClientRects().length);
       const unnamed=controls.filter(e=>![e.innerText,e.title,e.getAttribute('aria-label'),
         ...Array.from(e.labels??[],l=>l.innerText),e.querySelector('img')?.alt,
         ...((e.getAttribute('aria-labelledby')||'').split(/\s+/).map(id=>document.getElementById(id)?.innerText)),
         ['submit','reset','button'].includes(e.type)?e.value:''].some(x=>x?.trim())).length;
       return [document.documentElement.scrollWidth>innerWidth+1?'horizontal overflow':'',
         unnamed?unnamed+' controls without detectable names':'',
         controls.some(e=>e.getAttribute('role')==='button'&&e.tabIndex<0&&!e.matches(':disabled,[aria-disabled=true]'))?'non-focusable button':''].filter(Boolean);
     });
     if(issues.length)throw Error(s.name+' · '+issues.join(', '));
     shots.push([s.name+'.png',await page.screenshot({animations:'disabled',caret:'hide'})]);
     await page.close();
   }
 }finally{await browser.close()}
 if(head(root)!==revision||!clean(root))throw Error('Revision changed during capture');
 const folder=join(out(root),'visual');
 mkdirSync(folder,{recursive:true});
 for(const [file,bytes] of shots)writeFileSync(join(folder,file),bytes);
 stamp(root,shots.map(([file])=>'visual/'+file));
}
