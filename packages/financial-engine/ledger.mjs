// In-memory contract fixture. All amounts are integer centavos.
import assert from 'node:assert/strict';
const int=n=>{assert(Number.isSafeInteger(n));return n};
class Journal {
  #log=new Map();
  get entries(){return [...this.#log.values()]}
  post(id,lines,reverseOf=null){
    assert(typeof id==='string'&&id.length>0&&lines.length>=2);
    let net=0;
    for(const [name,n] of lines){assert(name&&int(n)!==0);net=int(net+n)}
    assert.equal(net,0,'Unbalanced posting');
    const entry=Object.freeze({id,lines:Object.freeze(lines.map(([a,b])=>Object.freeze([a,b]))),reverseOf});
    if(this.#log.has(id)){assert.deepEqual(this.#log.get(id),entry);return false}
    if(reverseOf!==null){
      assert(!this.entries.some(e=>e.reverseOf===reverseOf),'Already reversed');
      assert.deepEqual(lines,this.#log.get(reverseOf).lines.map(([k,v])=>[k,-v]));
    }
    this.#log.set(id,entry);
    return true;
  }
  reverse(id){return this.post('reverse:'+id,this.#log.get(id).lines.map(([k,v])=>[k,-v]),id)}
  balance(name){return this.entries.flatMap(e=>e.lines).reduce((s,[k,v])=>k===name?int(s+v):s,0)}
  refund(id,amount,confirmed){assert(int(amount)>0);return confirmed&&this.post(id,[['cash',amount],['expense',-amount]])}
}
// Input date keys are civil dates in Asia/Manila. Outflows precede same-day inflows.
export function headroom(cash,buffer,until,events){
 assert(int(buffer)>=0);
 let low=int(int(cash)-buffer),running=low;
 for(const e of events.filter(e=>e.date<until&&e.amount!==null&&(e.amount<0||e.received)).sort((a,b)=>a.date.localeCompare(b.date)||a.amount-b.amount)){
   running=int(running+int(e.amount));low=Math.min(low,running)
 }
 return {available:Math.max(0,low),shortfall:Math.max(0,-low)};
}
export function january(log,proposal=0){
 assert(int(proposal)>=0);
 return headroom(log.balance('cash'),100000,'2027-01-15',
   [[2,-proposal],[5,-600000],[10,-220000],[12,-300000],[15,1500000]].map(([d,amount])=>({date:'2027-01-'+String(d).padStart(2,'0'),amount,received:true})));
}
export function start(){
 const j=new Journal();j.post('open',[['cash',1500000],['equity',-1500000]]);return j;
}
export function fund(initial,target,pledges){
 const received=pledges.reduce((s,x)=>x.paid?int(s+int(x.amount)):s,0);
 return {balance:int(initial+received),gap:Math.max(0,target-received)};
}
export function split(total,n){
 assert(int(total)>=0&&int(n)>0);return Array.from({length:n},(_,i)=>Math.floor(total/n)+Number(i<total%n));
}
export function allocate(available,goals){
 return goals.map(n=>{assert(int(n)>=0);const amount=Math.min(n,available);available-=amount;return amount});
}
export function due(y,m,d){return Math.min(d,new Date(Date.UTC(y,m,0)).getUTCDate())}
export function disclosed(member){return {name:member.name,capacity:member.capacity}}
export function answer(intent,result){
 if(intent!=='available'||!Number.isSafeInteger(result?.available))return {requiresReview:true};
 return {centavos:result.available};
}
