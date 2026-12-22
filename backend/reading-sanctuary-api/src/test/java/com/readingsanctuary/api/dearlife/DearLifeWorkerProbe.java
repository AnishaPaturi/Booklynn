package com.readingsanctuary.api.dearlife;

import java.io.*;
import java.net.URI;
import java.net.http.*;
import java.util.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.*;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import static org.assertj.core.api.Assertions.*;

public class DearLifeWorkerProbe {
    // Loopback-only test transport. The Node harness signs with a disposable key.
    public static void main(String[] args) throws Exception {
        var json=new ObjectMapper();
        var config=json.readTree(new BufferedReader(new InputStreamReader(System.in)).readLine());
        var ds=new DriverManagerDataSource("jdbc:postgresql://127.0.0.1:"+config.get("port").asInt()+"/postgres",
            "probe",config.get("password").asString());
        var db=new JdbcTemplate(ds);
        var http=HttpClient.newHttpClient();
        var client=new DearLifeClient("","test","",json){
            boolean failOnce=true;
            @Override boolean enabled(){return true;}
            @Override JsonNode post(String action,Object payload){
                try{
                    URI uri=URI.create("http://127.0.0.1:"+config.get("bridge").asInt()+"/"+action);
                    var res=http.send(HttpRequest.newBuilder(uri).header("X-Test",config.get("token").asString())
                        .POST(HttpRequest.BodyPublishers.ofByteArray(json.writeValueAsBytes(payload))).build(),HttpResponse.BodyHandlers.ofByteArray());
                    if(res.statusCode()!=200)throw new IllegalStateException();
                    if(action.equals("events")&&failOnce){
                        // Simulate losing the acknowledgement after the receiver committed.
                        failOnce=false;
                        throw new IOException("Dropped response");
                    }
                    return json.readTree(res.body());
                }catch(Exception e){throw new RuntimeException(e);}
            }
        };
        var links=new DearLifeController(db,client,json);
        var worker=new DearLifeWorker(db,client,links,new TransactionTemplate(new DataSourceTransactionManager(ds)),json){
            @Override int streakDays(UUID account,java.time.ZoneId zone){return 7;}
            @Override boolean achieved(UUID account,UUID goal){return true;}
        };
        UUID owner=UUID.randomUUID(),book=UUID.randomUUID(),read=UUID.randomUUID();
        Jwt jwt=Jwt.withTokenValue("test").header("alg","none").subject(owner.toString()).build();
        db.update("insert into users(id,email) values(?,'worker@example.test')",owner);
        db.update("insert into books(id,created_by,title) values(?,?,'Worker book')",book,owner);
        db.update("insert into activity_sessions values(?,?,?,'READING',now()-interval '36 minutes',now(),2100,current_date)",owner,read,book);
        assertThat(links.pair(jwt,Map.of("code",config.get("code").asString()),new MockHttpServletRequest()).getStatusCode().value()).isEqualTo(200);
        worker.tick();
        assertThat(links.status(jwt).get("finished")).isEqualTo(false);
        assertThat(links.status(jwt).get("pending")).isEqualTo(2L);
        UUID retryId=db.queryForObject("select eid from dear_life_outbox where account=? and state='pending' and kind='reading'",UUID.class,owner);
        db.update("update dear_life_outbox set next_at=now() where account=?",owner);
        db.update("update dear_life_link set next_poll=now() where account=?",owner);
        worker.tick();
        assertThat(db.queryForObject("select attempts from dear_life_outbox where eid=?",Integer.class,retryId)).isEqualTo(2);
        assertThat(links.status(jwt).get("finished")).isEqualTo(true);
        db.update("insert into book_notes(book_id,title,content,note_category) values(?,'Private title','Journal sample','REFLECTION'),(?,'Secret','Note sample','NOTE')",book,book);
        db.update("""
            insert into illustrated_reviews(user_id,book_id,document_json,design_json)
            values(?,?,'{"sectionOrder":["myReview"],"sections":{"myReview":{"visible":true,"body":"Illustrated sample"},"notes":{"body":"Secret"}}}','{"image":"Secret"}')
            """,owner,book);
        assertThat(db.queryForObject("select count(*) from dear_life_journal where kind='illustratedReview' and account=?",Integer.class,owner)).isZero();
        db.update("update illustrated_reviews set privacy_settings=jsonb_build_object('shareWithDearLife',true) where book_id=?",book);
        db.update("insert into book_reviews(book_id,review) values(?,'Review sample')",book);
        db.update("insert into book_highlights(book_id,selected_text,annotation_note,location_type,start_location,end_location,color) values(?,'Highlight sample','Annotation sample','PDF_PAGE','1','1','BLUE')",book);
        db.update("insert into voice_notes(user_id,book_id,title,duration_ms,mime_type,byte_size,storage_key,transcript) values(?,?,'Voice sample',12000,'audio/mp4',1024,'private-recording','private-transcript')",owner,book);
        db.update("insert into notifications(user_id,category,kind,dedupe_key,title,body,reference_id) values(?,'MILESTONES','STREAK_MILESTONE','test','Private title','Secret','7')",owner);
        db.update("insert into reading_goals(user_id,goal_type,target_value,period_type,start_date) values(?,'READING_MINUTES',30,'DAILY',current_date)",owner);
        db.update("update dear_life_link set metrics_due=now() where account=?",owner);
        db.update("insert into local_audio_journal(user_id,book_id,entry_id,kind,changed_at,deleted,favorite,created_at,ended_at,listened_ms) values(?,?,?,'session',now(),false,false,now()-interval '25 minutes',now(),1200000)",owner,book,UUID.randomUUID());
        db.update("update dear_life_link set next_poll=now() where account=?",owner);
        worker.tick();
        assertThat(links.status(jwt).get("finished")).isEqualTo(true);
        db.update("update book_notes set content='Journal edited' where book_id=? and note_category='REFLECTION'",book);
        db.update("update activity_sessions set duration_seconds=1200 where event_id=?",read);
        db.update("update dear_life_link set next_poll=now() where account=?",owner);
        worker.tick();
        assertThat(links.status(jwt).get("finished")).isEqualTo(true);
        db.update("update illustrated_reviews set is_deleted=true where book_id=?",book);
        db.update("update book_highlights set annotation_note=null where book_id=?",book);
        db.update("delete from book_notes where book_id=?",book);
        db.update("delete from book_reviews where book_id=?",book);
        db.update("delete from voice_notes where book_id=?",book);
        db.update("update dear_life_link set next_poll=now() where account=?",owner);
        worker.tick();
        db.update("update illustrated_reviews set is_deleted=false where book_id=?",book);
        db.update("delete from book_highlights where book_id=?",book);
        db.update("update dear_life_link set next_poll=now() where account=?",owner);
        worker.tick();
        db.update("update illustrated_reviews set privacy_settings='{}' where book_id=?",book);
        // More than 128 KiB even though the row count is below 25.
        db.update("insert into book_notes(book_id,title,content,note_category) select ?,'Private title',repeat(chr(26085),3800),'NOTE' from generate_series(1,12)",book);
        for(int batch=0;batch<2;batch++){
            db.update("update dear_life_link set next_poll=now() where account=?",owner);
            worker.tick();
            assertThat(links.status(jwt).get("finished")).isEqualTo(batch==1);
        }
        db.update("update activity_sessions set duration_seconds=600 where event_id=?",read);
        assertThat(links.disconnect(jwt).getStatusCode().value()).isEqualTo(200);
        assertThat(links.status(jwt).get("connected")).isEqualTo(false);
        worker.tick();
        assertThat(db.queryForObject("select attempts from dear_life_outbox where account=? and rid=?",Integer.class,owner,read)).isZero();
        System.out.println("Worker delivery completed");
    }
}
