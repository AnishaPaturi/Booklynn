// Run from the Dear-Life checkout. Only the disposable test harness is used.
import {readFileSync,readdirSync} from 'node:fs';
import {pathToFileURL} from 'node:url';
import {resolve} from 'node:path';
import assert from 'node:assert/strict';
const {local,id}=await import(pathToFileURL(resolve('tests/local.mjs')).href);
const {sql,close}=await local();
try {
 const dir=new URL('../backend/reading-sanctuary-api/src/main/resources/db/migration/',import.meta.url);
 const version=f=>Number(f.match(/^V(\d+)__/)[1]);
 for(const file of readdirSync(dir).filter(x=>/^V\d+__.*\.sql$/.test(x)&&version(x)<=49).sort((a,b)=>version(a)-version(b))){
   try {await sql(readFileSync(new URL(file,dir),'utf8'))}
   catch(e){console.error(file,e.message);throw e}
 }
 if(process.argv[2]){
   const {createServer}=await import("node:http")
   const {spawn}=await import("node:child_process")
   const {once}=await import("node:events")
   const {project,totals}=await import(pathToFileURL(resolve("lib/book-activity.ts")).href)
   const password=id(),token=id()
   const port=(await sql('select inet_server_port() port')).rows[0].port
   await sql("create role probe login password '"+password+"';grant usage on schema public to probe;grant select,insert,update,delete on all tables in schema public to probe")
   const receiver=await local()
   const sums=[]
   const bridge=createServer(async(req,res)=>{
    if(req.headers['x-test']!==token){res.writeHead(403).end();return}
    try{
     let text='';for await(const b of req)text+=b
     const op=req.url.slice(1)
     const result=await receiver.call(op,JSON.parse(text),'rail')
     if(result.error)throw Error(result.error)
     if(op==='report'){
      const records=(await receiver.call('snapshot',{zone:'UTC'})).records
      sums.push(totals(project(records,'UTC'),'2000-01-01','2099-12-31').total)
     }
     res.end(JSON.stringify(result))
    }catch(e){console.error(e.message);res.writeHead(500).end()}
   })
   try{
    bridge.listen(0,'127.0.0.1');await once(bridge,'listening')
    const cfg=await receiver.call('snapshot',{zone:'UTC'})
    await receiver.call('settings',{zone:'UTC',permissions:cfg.permissions,history:0,prefs:{mappings:[],planner:true,widget:true,journal:false}})
    const {code}=await receiver.call('code')
    const child=spawn(process.argv[2],['@'+process.argv[3]],{stdio:['pipe','inherit','inherit']})
    child.stdin.end(JSON.stringify({port,password,token,code,bridge:bridge.address().port})+'\n')
    const [status]=await once(child,'exit')
    assert.equal(status,0)
    assert.deepEqual(sums,[35,55,40])
    assert.equal((await receiver.call('snapshot',{zone:'UTC'})).link,null)
    console.log('Cross-database flow verified',sums)
   } finally{bridge.close();await receiver.close()}
 }
 const account=id(),book=id(),event=id(),other=id();
 await sql("insert into users(id,email,password_hash,display_name) values($1,'reader@example.test','unused','Reader')",account);
 await sql("insert into books(id,created_by,title) values($1,$2,'Local test')",book,account);
 await sql("insert into dear_life_link(account,connection_id,linked,zone,history,grants,state) values($1,$2,now(),'UTC',0,'[]','active')",account,other);
 await sql("insert into activity_sessions values($1,$2,$3,'READING',now()-interval '36 minutes',now(),2100,current_date)",account,event,book);
 await sql("update activity_sessions set duration_seconds=1200 where event_id=$1",event);
 const row=(await sql("select * from dear_life_outbox where rid=$1",event)).rows[0];
 assert.equal(Number(row.revision),2);
 assert.equal((await sql('select seconds from dear_life_source where rid=$1',event)).rows[0].seconds,1200);
 await sql("delete from activity_sessions where event_id=$1",event);
 assert.equal((await sql('select removed from dear_life_outbox where rid=$1',event)).rows[0].removed,true);
 await sql("insert into local_audio_journal(user_id,book_id,entry_id,kind,changed_at,deleted,favorite,created_at,ended_at,listened_ms) values($1,$2,$3,'session',now(),false,false,now()-interval '25 minutes',now(),1200000)",account,book,id());
 assert.equal((await sql("select seconds from dear_life_source where kind='audio'")).rows[0].seconds,1200);
 await sql("update books set reading_status='COMPLETED',completed_at=current_date where id=$1",book);
 assert.equal((await sql("select extra from dear_life_source where kind='completion' and rid=$1",book)).rows[0].extra.completed,true);
 console.log('Booklynn SQL migration and outbox checks passed');
} finally {await close()}
