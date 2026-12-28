import {test} from 'node:test';
import pg from 'pg';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
test('disposable database retry and rollback',async()=>{
 const url=new URL(process.env.DATABASE_URL);
 assert.ok(['127.0.0.1','localhost'].includes(url.hostname)&&url.pathname==='/fixture','Requires local fixture database');
 const client=new pg.Client({connectionString:url.href});
 await client.connect();
 try{await client.query(readFileSync(new URL('../../../database/rehearsal.sql',import.meta.url),'utf8'))}
 finally{await client.end()}
});
