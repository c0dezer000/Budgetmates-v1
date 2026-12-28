import {test} from 'node:test';
import assert from 'node:assert/strict';
import {NestFactory} from '@nestjs/core';
import {AppModule} from '../dist/app.js';
test('synthetic payday API',async t=>{
 const app=await NestFactory.create(AppModule,{logger:false});
 t.after(()=>app.close());
 await app.listen(0,'127.0.0.1');
 const r=await fetch((await app.getUrl())+'/api/v1/demo/payday');
 assert.equal(r.status,200);
 assert.deepEqual(await r.json(),{currency:'PHP',unit:'centavos',cutoff:'2027-01-15',available:280000,shortfall:0});
});
