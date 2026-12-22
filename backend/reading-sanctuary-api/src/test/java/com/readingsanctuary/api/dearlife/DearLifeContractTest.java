package com.readingsanctuary.api.dearlife;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.*;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.ObjectMapper;
import static org.assertj.core.api.Assertions.*;

class DearLifeContractTest {
    static final ObjectMapper JSON=new ObjectMapper();
    static final DearLifeWorker worker=new DearLifeWorker(null,null,null,null,JSON);
    static final UUID account=UUID.randomUUID(),connection=UUID.randomUUID();

    static Map<String,Object> session(String kind,int seconds) {
        Map<String,Object> row=new HashMap<>();
        row.put("kind",kind);row.put("account",account);
        row.put("book_id",UUID.randomUUID());row.put("eid",UUID.randomUUID());row.put("rid",UUID.randomUUID());
        row.put("removed",false);row.put("revision",1L);row.put("extra","{}");
        Instant end=Instant.now().minusSeconds(10);
        row.put("occurred",Timestamp.from(end.minusSeconds(seconds+20)));
        row.put("created",Timestamp.from(end));row.put("ending",Timestamp.from(end));
        row.put("seconds",seconds);row.put("title","Café");row.put("author","Test Author");
        row.put("note","Never export this field");
        if(kind.equals("reading"))row.put("pages",14);
        return row;
    }
    @Test void permissionProjection() {
        var row=session("reading",2100);
        assertThat(worker.build(row,Set.of("metadata"),connection)).isNull();
        String limited=JSON.writeValueAsString(worker.build(row,Set.of("reading"),connection));
        assertThat(limited).doesNotContain("Café","Author","activeSeconds","pages","note");
        row.put("title","file:///private/book.pdf");
        row.put("author","content://media/42");
        var full=worker.build(row,Set.of("reading","metadata","readingDuration","pages"),connection);
        assertThat(JSON.writeValueAsString(full)).contains("2100","pages").doesNotContain("file:","content:","note");
        row.put("removed",true);
        var deletion=worker.build(row,Set.of("reading"),connection);
        assertThat(deletion.get("type")).isEqualTo("reading.session.deleted");
        assertThat(deletion.get("payload")).isEqualTo(Map.of());
    }
    @Test void privateTextRequiresItsOwnPermissionAndCannotCarryMedia(){
        var row=session("reading",1);
        row.remove("ending");
        row.put("kind","reflection");
        row.put("extra",JSON.writeValueAsString(Map.of("text","Personal reflection")));
        assertThat(worker.build(row,Set.of("notes","metadata","reviews"),connection)).isNull();
        var exports=worker.build(row,Set.of("journal"),connection);
        assertThat(exports.get("type")).isEqualTo("reflection.upserted");
        assertThat(JSON.writeValueAsString(exports)).doesNotContain("Author","Café");
        for(String unsafe: List.of("content://local/item","file:///secret","data:audio/mp4;base64,AAAA",
                "Bearer private","C:\\private\\voice.mp3","a".repeat(4001))){
            row.put("extra",JSON.writeValueAsString(Map.of("text",unsafe)));
            assertThat(worker.build(row,Set.of("journal"),connection)).isNull();
        }
    }

    // Output a signed fixture for the Dear, Life function test harness.
    public static void main(String[] args) throws Exception {
        new DearLifeContractTest().permissionProjection();
        var grants=Set.of("reading","listening","metadata","readingDuration","listeningDuration","pages");
        var events=new ArrayList<Map<String,Object>>();
        events.add(worker.build(session("reading",2100),grants,connection));
        events.add(worker.build(session("audio",1200),grants,connection));
        var corrected=session("reading",1200);
        corrected.put("rid",events.getFirst().get("recordId"));
        corrected.put("revision",2L);
        events.add(worker.build(corrected,grants,connection));
        byte[] body=JSON.writeValueAsBytes(Map.of("events",events));
        String nonce=UUID.randomUUID().toString(),ts=Long.toString(Instant.now().getEpochSecond());
        String key=UUID.randomUUID().toString();
        String signature=DearLifeClient.signature(key,"/functions/v1/booklynn/v1/events",ts,nonce,body);
        System.out.println(JSON.writeValueAsString(Map.of("secret",key,"timestamp",ts,"nonce",nonce,
                "signature",signature,"body",Base64.getEncoder().encodeToString(body))));
    }
}
