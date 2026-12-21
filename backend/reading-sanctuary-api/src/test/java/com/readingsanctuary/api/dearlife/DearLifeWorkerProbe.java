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
        var worker=new DearLifeWorker(db,client,links,new TransactionTemplate(new DataSourceTransactionManager(ds)),json);
        UUID owner=UUID.randomUUID(),book=UUID.randomUUID(),read=UUID.randomUUID();
        Jwt jwt=Jwt.withTokenValue("test").header("alg","none").subject(owner.toString()).build();
        db.update("insert into users(id,email) values(?,'worker@example.test')",owner);
        db.update("insert into books(id,created_by,title) values(?,?,'Worker book')",book,owner);
        db.update("insert into activity_sessions values(?,?,?,'READING',now()-interval '36 minutes',now(),2100,current_date)",owner,read,book);
        assertThat(links.pair(jwt,Map.of("code",config.get("code").asString()),new MockHttpServletRequest()).getStatusCode().value()).isEqualTo(200);
        worker.tick();
        assertThat(links.status(jwt).get("finished")).isEqualTo(false);
        assertThat(links.status(jwt).get("pending")).isEqualTo(1L);
        UUID retryId=db.queryForObject("select eid from dear_life_outbox where account=? and state='pending'",UUID.class,owner);
        db.update("update dear_life_outbox set next_at=now() where account=?",owner);
        db.update("update dear_life_link set next_poll=now() where account=?",owner);
        worker.tick();
        assertThat(db.queryForObject("select attempts from dear_life_outbox where eid=?",Integer.class,retryId)).isEqualTo(2);
        assertThat(links.status(jwt).get("finished")).isEqualTo(true);
        db.update("insert into local_audio_journal(user_id,book_id,entry_id,kind,changed_at,deleted,favorite,created_at,ended_at,listened_ms) values(?,?,?,'session',now(),false,false,now()-interval '25 minutes',now(),1200000)",owner,book,UUID.randomUUID());
        db.update("update dear_life_link set next_poll=now() where account=?",owner);
        worker.tick();
        assertThat(links.status(jwt).get("finished")).isEqualTo(true);
        db.update("update activity_sessions set duration_seconds=1200 where event_id=?",read);
        db.update("update dear_life_link set next_poll=now() where account=?",owner);
        worker.tick();
        assertThat(links.status(jwt).get("finished")).isEqualTo(true);
        db.update("update activity_sessions set duration_seconds=600 where event_id=?",read);
        assertThat(links.disconnect(jwt).getStatusCode().value()).isEqualTo(200);
        assertThat(links.status(jwt).get("connected")).isEqualTo(false);
        worker.tick();
        assertThat(db.queryForObject("select attempts from dear_life_outbox where account=? and rid=?",Integer.class,owner,read)).isZero();
        System.out.println("Worker delivery completed");
    }
}
