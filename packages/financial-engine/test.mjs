import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {start,january,headroom,fund,split,allocate,due,disclosed,answer} from './ledger.mjs';
const expense=[['cash',-35000],['expense',35000]];
test('FIN-001 rejects incomplete writes and keeps the prior balance',()=>{
 const j=start();assert.throws(()=>j.post('bad',[['cash',15],['expense',-14]]));assert.equal(j.balance('cash'),1500000);
});
test('FIN-002 transfer preserves consolidated cash and income',()=>{
 const j=start();j.post('transfer',[['cash',-10000],['wallet',10000]]);
 assert.equal(j.balance('cash')+j.balance('wallet'),1500000);assert.equal(j.balance('income'),0);
});
test('FIN-003 installment payment reduces debt without duplicating spending',()=>{
 const j=start();j.post('buy',[['expense',1200000],['loan',-1200000]]);
 j.post('pay',[['cash',-200000],['loan',200000]]);
 assert.equal(j.balance('expense'),1200000);assert.equal(j.balance('loan'),-1000000);
});
test('FIN-004 budget and mutation control',()=>{
 const j=start();assert.equal(january(j).available,280000);
 const contract=f=>assert.equal(f(j).available,280000);
 assert.throws(()=>contract(()=>({available:380000})));
 j.post('save',[['cash',-20000],['protected',20000]]);
 assert.equal(january(j).available,260000);
});
test('FIN-005 separate shared goal and uncollected pledge',()=>{
 assert.deepEqual(fund(2000000,1500000,[{paid:true,amount:840000},{paid:true,amount:500000},{paid:false,amount:160000}]),{balance:3340000,gap:160000});
});
test('FIN-006 pending and confirmed refund',()=>{
 const j=start();j.post('buy',expense);j.refund('return',10000,false);assert.equal(j.balance('expense'),35000);
 j.refund('return',10000,true);assert.equal(j.balance('expense'),25000);
});
test('FIN-007 centavo split and integer rejection',()=>{
 assert.deepEqual(split(100,3),[34,33,33]);
 assert.throws(()=>split(1.25,2));assert.throws(()=>start().post('a',[['cash',.5],['expense',-.5]]));
});
test('FIN-008 expected income and zero income',()=>{
 const rows=[{date:'2027-01-01',amount:500},{date:'2027-01-03',amount:-500}];
 assert.equal(headroom(0,0,'2027-01-05',rows).shortfall,500);
 rows[0].received=true;assert.equal(headroom(0,0,'2027-01-05',rows).shortfall,0);
});
test('FIN-009 competing allocations',()=>assert.deepEqual(allocate(100,[70,90,5]),[70,30,0]));
test('FIN-010 expense, compensating entry and audit link',()=>{
 const j=start();j.post('expense',expense);assert.equal(january(j).available,245000);
 j.reverse('expense');j.reverse('expense');assert.equal(january(j).available,280000);assert.equal(j.entries.length,3);assert.equal(j.entries[2].reverseOf,'expense');
});
test('FIN-011 overlapping retry requests serialized in one JS process',async()=>{
 const j=start();await Promise.all(Array.from({length:12},async()=>{await Promise.resolve();j.post('offline',expense)}));
 assert.equal(january(j).available,245000);assert.throws(()=>j.post('offline',[['a',10],['b',-10]]));
});
test('FIN-012 payday cutoff, preview isolation and short months',()=>{
 const j=start();assert.deepEqual(january(j,400000),{available:0,shortfall:120000});assert.equal(j.entries.length,1);
 assert.equal(due(2027,2,31),28);assert.equal(due(2028,2,31),29);
});
test('BM-FIN-001 loopback HTTP sample response',async t=>{
 const j=start();const server=createServer((req,res)=>res.end(JSON.stringify(january(j))));
 await new Promise(r=>server.listen(0,'127.0.0.1',r));t.after(()=>server.close());
 const data=await(await fetch('http://127.0.0.1:'+server.address().port+'/available')).json();
 assert.deepEqual(data,{available:280000,shortfall:0});
});
test('capacity-only projection and deterministic assistant contract',()=>{
 assert.deepEqual(disclosed({name:'Sam',capacity:1100000,private:2000000}),{name:'Sam',capacity:1100000});
 assert.deepEqual(answer('available',january(start())),{centavos:280000});
 for(const args of [['available',null],['transfer',{}],['override 2900',{}]])assert.ok(answer(...args).requiresReview);
});
