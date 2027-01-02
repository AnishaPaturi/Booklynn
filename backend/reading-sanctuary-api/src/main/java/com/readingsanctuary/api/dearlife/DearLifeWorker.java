package com.readingsanctuary.api.dearlife;

import java.sql.Timestamp;
import java.time.*;
import java.time.temporal.ChronoUnit;
import java.util.*;
import java.util.concurrent.ThreadLocalRandom;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

@Service
class DearLifeWorker {
    private final JdbcTemplate db;
    @org.springframework.beans.factory.annotation.Autowired
    private com.readingsanctuary.api.analytics.service.ReadingStreakService streaks;
    @org.springframework.beans.factory.annotation.Autowired
    private com.readingsanctuary.api.analytics.service.ReadingGoalService goals;
    @org.springframework.beans.factory.annotation.Autowired
    private com.readingsanctuary.api.bookmetadata.cover.service.BookCoverService covers;
    private final DearLifeClient client;
    private final DearLifeController links;
    private final TransactionTemplate tx;
    private final ObjectMapper json;
    DearLifeWorker(JdbcTemplate db,DearLifeClient client,DearLifeController links,TransactionTemplate tx,ObjectMapper json){
        this.db=db;this.client=client;this.links=links;this.tx=tx;this.json=json;
    }

    @Scheduled(fixedDelayString="${dear-life.interval-ms:5000}",initialDelay=10000)
    void tick(){
        if(!client.enabled())return;
        db.update("delete from dear_life_pair_limit where starts<now()-interval '1 day'");
        for(int i=0;i<8;i++){
            var jobs=db.queryForList("""
              update dear_life_link set lease=gen_random_uuid(),attempted=now(),next_poll=now()+interval '100 seconds'
              where account=(select account from dear_life_link where state<>'revoked' and next_poll<=now()
                order by next_poll limit 1 for update skip locked)
              returning account,connection_id,lease,state,request_id
              """);
            if(jobs.isEmpty())return;
            var job=jobs.getFirst();
            UUID account=(UUID)job.get("account"),connection=(UUID)job.get("connection_id"),lease=(UUID)job.get("lease");
            try{
                if("revoking".equals(job.get("state"))){links.revoke(account,connection);continue;}
                deliver(account,connection,lease,(UUID)job.get("request_id"));
            }catch(RuntimeException e){
                if(e instanceof DearLifeClient.Failure f && f.status==403){links.retire(account,connection);continue;}
                db.update("""
                  update dear_life_link set lease=null,next_poll=now()+interval '1 minute',error='delivery_unavailable'
                  where account=? and lease=?
                  """,account,lease);
            }
        }
    }

    private void achievement(UUID account, String kind, UUID rid, int value) {
        db.update("""
            insert into dear_life_achievement as a(account,kind,rid,value)
            values(?,?,?,?) on conflict(account,kind,rid) do update
            set value=excluded.value,occurred=now() where a.value<>excluded.value
            """,account,kind,rid,value);
    }

    // Reuse Booklynn's goal and streak rules, including freezes. Only changes enqueue events.
    int streakDays(UUID account,ZoneId zone){return streaks.calculateStreaks(account,zone).currentStreak();}
    boolean achieved(UUID account, UUID goal){return goals.calculateProgress(account,goal).completed();}

    private void metrics(UUID account, UUID lease, ZoneId zone, Set<String> grants, boolean refresh) {
        if(!refresh && db.queryForList("""
            select account from dear_life_link where account=? and lease=? and metrics_due<=now()
            """,account,lease).isEmpty())return;
        if(grants.contains("streaks")){
            UUID rid=UUID.nameUUIDFromBytes(("streak:"+account).getBytes(java.nio.charset.StandardCharsets.UTF_8));
            achievement(account,"streak",rid,streakDays(account,zone));
        }
        if(grants.contains("goals")){
            for(UUID goal:db.queryForList("select id from reading_goals where user_id=? and is_active",UUID.class,account)){
                achievement(account,"goal",goal,achieved(account,goal)?1:0);
            }
        }
        db.update("update dear_life_link set metrics_due=now()+interval '5 minutes' where account=? and lease=?",account,lease);
    }

    private void deliver(UUID account,UUID connection,UUID lease,UUID previous) {
        var identity=DearLifeController.identity(account,connection);
        var status=client.post("status",identity);
        if(!connection.toString().equals(status.get("connectionId").asString()))throw new IllegalStateException();
        UUID request=UUID.fromString(status.get("requestId").asString());
        Set<String> grants=new HashSet<>();
        for(JsonNode grant:status.get("permissions"))grants.add(grant.asString());
        ZoneId zone=ZoneId.of(status.get("timezone").asString());
        int history=status.get("history").asInt();
        OffsetDateTime cutoff=history==0?OffsetDateTime.parse("0001-01-01T00:00:00Z"):
            OffsetDateTime.parse(status.get("linked").asString()).atZoneSameInstant(zone)
            .toLocalDate().minusDays(history-1L).atStartOfDay(zone).toOffsetDateTime();
        boolean valid=Boolean.TRUE.equals(tx.execute(ignored->{
            if(db.update("""
                update dear_life_link set grants=?::jsonb,zone=?,history=?,request_id=?,error=null
                where account=? and lease=? and state='active'
                """,status.get("permissions").toString(),zone.getId(),history,request,account,lease)==0)return false;
            if(!request.equals(previous)){
                db.update("""
                  update dear_life_outbox set state='pending',attempts=0,next_at=now(),error=null,
                    revision=revision+1,eid=gen_random_uuid(),created=now(),digest=null
                  where account=? and removed
                  """,account);
                db.update("""
                  update dear_life_outbox set state='skipped' where account=? and not removed and occurred<? and state<>'delivered'
                  """,account,cutoff);
                db.update("""
                  insert into dear_life_outbox as q(account,kind,rid,occurred)
                  select account,kind,rid,occurred from dear_life_export
                  where account=? and occurred>=? and (kind<>'completion' or extra->>'completed'='true'
                    or exists(select 1 from dear_life_outbox o where o.account=? and o.kind='completion' and o.rid=dear_life_export.rid))
                  on conflict(account,kind,rid) do update set state='pending',attempts=0,error=null,
                    revision=q.revision+1,eid=gen_random_uuid(),created=clock_timestamp(),digest=null,
                    occurred=excluded.occurred,next_at=now(),removed=false
                  """,account,cutoff,account);
            }
            return true;
        }));
        if(!valid)return;
        boolean metricFailure=false;
        try {
            metrics(account,lease,zone,grants,!request.equals(previous));
        } catch(RuntimeException ex) {
            // A temporarily unavailable analytics repository must not stall session delivery.
            metricFailure=true;
        }
        var rows=db.queryForList("""
            select q.*,s.occurred source_time,s.book_id,s.ending,s.seconds,s.pages,s.extra,
              b.cover_storage_key, b.original_cover_reference_url, b.isbn, c.cover resolved_cover,
              coalesce(b.title,a.title) title,coalesce(a.author,
               (select min(au.name) from book_authors ba join authors au on au.id=ba.author_id where ba.book_id=b.id)) author
            from dear_life_outbox q
            left join dear_life_export s on s.account=q.account and s.kind=q.kind and s.rid=q.rid
            left join books b on b.id=s.book_id and b.created_by=q.account and q.kind<>'listening'
            left join dear_life_cover_lookup c on c.book_id=b.id and c.title=b.title
              and c.author=(select min(au.name) from book_authors ba join authors au on au.id=ba.author_id where ba.book_id=b.id)
            left join audiobooks a on a.id=s.book_id and a.user_id=q.account and q.kind='listening'
            where q.account=? and q.state='pending' and q.next_at<=now()
            order by q.next_at,q.created limit 25
            """,account);
        var events=new ArrayList<Map<String,Object>>();
        Map<UUID,Integer> attempts=new HashMap<>();
        int bytes=13; // {"events":[]} plus separators below
        for(var row:rows){
            UUID eid=(UUID)row.get("eid");
            var event=build(row,grants,connection);
            if(event==null){
                db.update("update dear_life_outbox set state='skipped' where eid=?",eid);
                continue;
            }
            byte[] encoded=json.writeValueAsBytes(event);
            if(bytes+encoded.length+1>131072)break; // leave remainder pending
            bytes+=encoded.length+1;
            String hash=DearLifeClient.digest(encoded);
            if(row.get("digest")!=null&&!hash.equals(row.get("digest"))){
                db.update("""
                  update dear_life_outbox set revision=revision+1,eid=gen_random_uuid(),created=now(),
                    digest=null,attempts=0 where eid=?
                  """,eid);
                continue;
            }
            if(db.update("update dear_life_outbox set digest=?,attempts=attempts+1 where eid=?",hash,eid)==1){
                events.add(event);
                attempts.put(eid,(Integer)row.get("attempts")+1);
            }
        }
        if(!events.isEmpty()){
            if(!active(account,lease))return;
            try{
                var results=client.post("events",Map.of("events",events)).get("results");
                for(var result:results){
                    UUID id=UUID.fromString(result.get("eventId").asString());
                    Integer attempt=attempts.get(id);
                    if(attempt==null)continue;
                    int code=result.get("status").asInt();
                    if(code==200&&Set.of("processed","duplicate","stale").contains(result.path("state").asString())){
                        db.update("update dear_life_outbox set state='delivered',error=null where eid=?",id);
                        db.update("update dear_life_link set synced=now() where account=? and lease=?",account,lease);
                    }else if("revoked".equals(result.path("error").asString())){
                        links.retire(account,connection);return;
                    }else failure(id,attempt,code);
                    attempts.remove(id);
                }
            }finally{
                attempts.forEach((id,count)->failure(id,count,503));
            }
        }
        if(!active(account,lease))return;
        var counts=db.queryForMap("""
            select count(*) filter(where state='delivered') exported,
            count(*) filter(where state in ('pending','failed')) pending,
            count(*) filter(where state='pending' and next_at<=now()) ready
            from dear_life_outbox where account=?
            """,account);
        boolean finished=!metricFailure && ((Number)counts.get("pending")).longValue()==0;
        if(metricFailure)db.update("update dear_life_link set error='metrics_unavailable',metrics_due=now() where account=? and lease=?",account,lease);
        var report=new HashMap<>(identity);
        report.put("requestId",request);report.put("exported",counts.get("exported"));
        report.put("pending",counts.get("pending"));report.put("finished",finished);
        if(!rows.isEmpty()||!request.equals(previous)||finished!=status.path("finished").asBoolean())client.post("report",report);
        db.update("""
          update dear_life_link set finished=?,lease=null,next_poll=now()+?*interval '1 second'
          where account=? and lease=?
          """,finished,((Number)counts.get("ready")).longValue()>0?2:30,account,lease);
    }
    private boolean active(UUID account,UUID lease){
        return !db.queryForList("select 1 from dear_life_link where account=? and lease=? and state='active'",account,lease).isEmpty();
    }
    private void failure(UUID id,int attempts,int status){
        boolean retry=attempts<12&&(status==408||status==429||status>=500);
        int delay=ThreadLocalRandom.current().nextInt(1,Math.min(3600,1<<Math.min(12,attempts))+1);
        db.update("""
            update dear_life_outbox set state=?,next_at=now()+?*interval '1 second',error=? where eid=?
            """,retry?"pending":"failed",status==429?Math.max(60,delay):delay,"http_"+status,id);
    }
    static String stamp(Object time){
        return ((Timestamp)time).toInstant().truncatedTo(ChronoUnit.MILLIS).toString();
    }
    private static final java.util.regex.Pattern UNSAFE=java.util.regex.Pattern.compile(
            "(?i)content:|file:|data:|https?:|bearer\\s|[a-z]:/|(?:^|\\s)/|\\\\|[a-z0-9+/_=-]{100,}|[\\p{Cntrl}&&[^\\r\\n\\t]]");
    private static boolean safeText(Object value,int max){
        return value instanceof String text && !text.isBlank() && text.length()<=max && !UNSAFE.matcher(text).find();
    }
    private static void metadata(Map<String,Object> payload,String key,Object value){
        if(safeText(value,240))payload.put(key,value);
    }


    private String exportCover(Map<String,Object> row) {
        if (covers != null && row.get("cover_storage_key") != null
                && row.get("account") instanceof UUID account && row.get("book_id") instanceof UUID book) {
            try (var in = covers.getExistingCover(account, book).resource().getInputStream()) {
                byte[] bytes = in.readNBytes(5 * 1024 * 1024 + 1);
                if (bytes.length <= 5 * 1024 * 1024) {
                    try (var imageInput = javax.imageio.ImageIO.createImageInputStream(new java.io.ByteArrayInputStream(bytes))) {
                        var readers = javax.imageio.ImageIO.getImageReaders(imageInput);
                        if (readers.hasNext()) {
                            var reader = readers.next();
                            try {
                                reader.setInput(imageInput);
                                int w = reader.getWidth(0), h = reader.getHeight(0);
                                if (w > 0 && h > 0 && (long) w * h <= 16000000L) {
                                    var source = reader.read(0);
                                    double scale = Math.min(1.0, 320.0 / Math.max(w, h));
                                    var thumb = new java.awt.image.BufferedImage(Math.max(1,(int)(w*scale)),Math.max(1,(int)(h*scale)),java.awt.image.BufferedImage.TYPE_INT_RGB);
                                    var g = thumb.createGraphics();
                                    try {
                                        g.setColor(java.awt.Color.WHITE);
                                        g.fillRect(0,0,thumb.getWidth(),thumb.getHeight());
                                        g.setRenderingHint(java.awt.RenderingHints.KEY_INTERPOLATION,java.awt.RenderingHints.VALUE_INTERPOLATION_BILINEAR);
                                        g.drawImage(source,0,0,thumb.getWidth(),thumb.getHeight(),null);
                                    } finally { g.dispose(); }
                                    var out = new java.io.ByteArrayOutputStream();
                                    if (javax.imageio.ImageIO.write(thumb,"jpeg",out) && out.size() <= 65000)
                                        return "data:image/jpeg;base64," + Base64.getEncoder().encodeToString(out.toByteArray());
                                }
                            } finally { reader.dispose(); }
                        }
                    }
                }
            } catch (Exception ignored) { /* Missing artwork must not block metadata delivery. */ }
        }
        if (row.get("original_cover_reference_url") instanceof String url &&
                url.matches("https://covers\\.openlibrary\\.org/b/(isbn|id)/[0-9X]{1,16}-[SML]\\.jpg")) return url;
        if (row.get("resolved_cover") instanceof String resolved &&
                (resolved.matches("https://covers\\.openlibrary\\.org/b/id/[0-9]{1,16}-M\\.jpg")
                    || (resolved.length() <= 90000 && resolved.startsWith("data:image/jpeg;base64,")))) return resolved;
        if (row.get("isbn") instanceof String raw) {
            String isbn = raw.replaceAll("[ -]", "").toUpperCase(Locale.ROOT);
            if (isbn.matches("[0-9]{9}[0-9X]|[0-9]{13}"))
                return "https://covers.openlibrary.org/b/isbn/" + isbn + "-M.jpg";
        }
        return null;
    }

    Map<String,Object> build(Map<String,Object> row,Set<String> grants,UUID connection){
        String kind=row.get("kind").toString();
        String category=switch(kind){case "audio"->"listening";case "goal"->"goals";case "rating"->"ratings";
            case "review","illustratedReview"->"reviews";
            case "reflection"->"journal";
            case "annotation"->"annotations";
            case "note"->"notes";
            case "highlight"->"highlights";
            case "streak","milestone"->"streaks";
            default->kind;};
        boolean deleted=Boolean.TRUE.equals(row.get("removed"));
        if(!grants.contains(category)||(!deleted&&row.get("extra")==null)|| (deleted && kind.equals("metadata")))return null;
        var event=new TreeMap<>(DearLifeController.identity((UUID)row.get("account"),connection));
        event.put("source","booklynn");event.put("version",1);event.put("eventId",row.get("eid"));
        event.put("recordId",row.get("rid"));event.put("revision",row.get("revision"));
        var occurred=row.get("source_time")!=null?row.get("source_time"):row.get("occurred");
        event.put("occurredAt",stamp(occurred));
        Timestamp created=(Timestamp)row.get("created");
        for(String key:List.of("occurred","source_time","ending"))if(row.get(key) instanceof Timestamp t&&t.after(created))created=t;
        event.put("createdAt",stamp(created));
        var payload=new TreeMap<String,Object>();
        event.put("payload",payload);
        event.put("type",switch(kind){
            case "metadata" -> "book.metadata.updated";
            case "status" -> "reading.status.changed";
            case "rating" -> "rating.upserted";
            case "progress" -> "reading.progress.updated";
            case "goal" -> "goal.upserted";
            case "voice" -> deleted?"voice.deleted":"voice.metadata.upserted";
            case "streak" -> "streak.updated";
            case "milestone" -> "milestone.achieved";
            case "illustratedReview","review","note","annotation","highlight","reflection" -> kind+(deleted?".deleted":".upserted");
            case "completion" -> "book.completed";
            default -> category+".session."+(deleted?"deleted":((Number)row.get("revision")).longValue()>1?"corrected":"completed");
        });
        if(deleted)return event;
        payload.putAll(json.readValue(row.get("extra").toString(),new tools.jackson.core.type.TypeReference<Map<String,Object>>(){}));
        if(kind.equals("goal")&&Boolean.TRUE.equals(payload.get("achieved")))event.put("type","goal.achieved");
        if(payload.containsKey("text")&&!safeText(payload.get("text"),4000))return null;
        if(payload.containsKey("label")&&!safeText(payload.get("label"),240))return null;
        if(row.get("book_id")!=null)payload.put("bookId",row.get("book_id"));
        if(grants.contains("metadata")){
            metadata(payload,"title",row.get("title"));metadata(payload,"author",row.get("author"));
            if (kind.equals("metadata") || kind.equals("status")) {
                String cover = exportCover(row);
                if (cover != null) payload.put("cover", cover);
            }
        }
        if(row.get("ending")!=null){
            payload.put("end",stamp(row.get("ending")));
            if(grants.contains(category+"Duration"))payload.put("activeSeconds",row.get("seconds"));
            if(grants.contains("pages")&&row.get("pages")!=null)payload.put("pages",row.get("pages"));
        }
        return event;
    }
}
