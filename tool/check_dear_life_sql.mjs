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
 for(const file of readdirSync(dir).filter(x=>/^V\d+__.*\.sql$/.test(x)&&version(x)<=51).sort((a,b)=>version(a)-version(b))){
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
   const sums=[], snapshots=[]
   const bridge=createServer(async(req,res)=>{
    if(req.headers['x-test']!==token){res.writeHead(403).end();return}
    try{
     const parts=[];for await(const b of req)parts.push(b)
     const text=Buffer.concat(parts).toString('utf8')
     const op=req.url.slice(1)
     const result=await receiver.call(op,JSON.parse(text),'rail')
     if(result.error)throw Error(result.error)
     if(op==='report'){
      const records=(await receiver.call('snapshot',{zone:'UTC'})).records
      snapshots.push(records)
      sums.push(totals(project(records,'UTC'),'2000-01-01','2099-12-31').total)
     }
     res.end(JSON.stringify(result))
    }catch(e){console.error(e.message);res.writeHead(500).end()}
   })
   try{
    bridge.listen(0,'127.0.0.1');await once(bridge,'listening')
    const cfg=await receiver.call('snapshot',{zone:'UTC'})
    await receiver.call('settings',{zone:'UTC',permissions:[...cfg.permissions,'notes','journal','highlights','annotations','voice','reviews'],history:0,prefs:{mappings:[],planner:true,widget:true,journal:false}})
    const {code}=await receiver.call('code')
    const child=spawn(process.argv[2],['@'+process.argv[3]],{stdio:['pipe','inherit','inherit']})
    child.stdin.end(JSON.stringify({port,password,token,code,bridge:bridge.address().port})+'\n')
    const [status]=await once(child,'exit')
    assert.equal(status,0)
    assert.deepEqual(sums,[35,55,40,40,40,40,40])
    const {records}=await receiver.call('snapshot',{zone:'UTC'})
    assert.equal(records.filter(x=>x.kind==='note'&&x.data.text==='日'.repeat(3800)).length,12)
    const has=(i,k)=>snapshots[i].some(x=>x.kind===k)
    assert.equal(has(3,'highlight'),true)
    for(const k of ['annotation','note','reflection','voice','review','illustratedReview']) assert.equal(has(3,k),false,k)
    assert.equal(has(4,'illustratedReview'),true)
    assert.equal(has(4,'highlight'),false)
    assert.equal(has(6,'illustratedReview'),false)
    const record=k=>snapshots[2].find(x=>x.kind===k&&x.data.text?.length!==3800)?.data
    for (const [kind,text] of Object.entries({illustratedReview:'Illustrated sample',note:'Note sample',reflection:'Journal edited',review:'Review sample',highlight:'Highlight sample',annotation:'Annotation sample'})) assert.equal(record(kind)?.text,text,kind)
    assert.equal(record('voice').seconds,12)
    assert.equal(record('voice').label,'Voice sample')
    assert.equal(record('streak').days,7)
    assert.equal(record('milestone').label,'7-day reading streak')
    assert.equal(record('goal').achieved,true)
    assert.doesNotMatch(JSON.stringify(snapshots),/private-recording|private-transcript|Private title|Secret/i)
    console.log('Journal, voice metadata, streak, goal and milestone assertions passed')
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
 await sql("insert into book_notes(book_id,title,content,note_category) values($1,'secret','no grant','NOTE')",book)
 assert.equal((await sql("select count(*) n from dear_life_outbox where account=$1 and kind='note'",account)).rows[0].n,'0')
 await sql("update dear_life_link set grants='[\"notes\"]' where account=$1",account)
 assert.equal((await sql("select count(*) n from dear_life_export where account=$1 and kind='note'",account)).rows[0].n,'1')
 await sql("update book_notes set content='edited' where book_id=$1",book)
 const removed=async()=> (await sql("select removed from dear_life_outbox where account=$1 and kind='note'",account)).rows[0].removed
 assert.equal(await removed(),false)
 await sql("update books set deleted_at=now() where id=$1",book)
 assert.equal(await removed(),true)
 await sql("update books set deleted_at=null where id=$1",book)
 assert.equal(await removed(),false)
 await sql("update book_notes set note_category='REFLECTION' where book_id=$1",book)
 assert.equal(await removed(),true)
 await sql("update dear_life_link set grants='[]' where account=$1",account)
 assert.equal((await sql("select count(*) n from dear_life_export where account=$1 and kind='note'",account)).rows[0].n,'0')
 console.log('Booklynn SQL migration and outbox checks passed');
} finally {await close()}
