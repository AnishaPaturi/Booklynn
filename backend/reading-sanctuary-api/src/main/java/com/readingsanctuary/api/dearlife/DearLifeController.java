package com.readingsanctuary.api.dearlife;

import java.time.*;
import java.util.*;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.ResponseEntity;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

@RestController
@RequestMapping("/api/v1/dear-life")
public class DearLifeController {
    private final JdbcTemplate db;
    private final DearLifeClient remote;
    private final ObjectMapper json;
    DearLifeController(JdbcTemplate db, DearLifeClient remote,ObjectMapper json){
        this.db=db;this.remote=remote;this.json=json;
    }
    private static UUID user(Jwt jwt){return UUID.fromString(jwt.getSubject());}
    static Map<String,Object> identity(UUID account, UUID connection){
        return Map.of("account",account,"connectionId",connection);
    }
    private ResponseEntity<?> error(int status,String message){
        return ResponseEntity.status(status).body(Map.of("error",message));
    }

    @GetMapping("/status")
    public Map<String,Object> status(@AuthenticationPrincipal Jwt jwt){
        UUID account=user(jwt);
        var rows=db.queryForList("""
            select l.*,
              (select count(*) from dear_life_outbox where account=l.account and state='pending') pending,
              (select count(*) from dear_life_outbox where account=l.account and state='failed') failed
            from dear_life_link l where account=? and state<>'revoked'
            """,account);
        Map<String,Object> result=new LinkedHashMap<>();
        result.put("configured",remote.enabled());
        result.put("connected",false);
        if(rows.isEmpty())return result;
        var row=rows.getFirst();
        result.put("connected","active".equals(row.get("state")));
        result.put("state",row.get("state"));
        result.put("connectionId",row.get("connection_id"));
        result.put("permissions",json.readTree(row.get("grants").toString()));
        result.put("timezone",row.get("zone"));
        for(String name:List.of("history","finished","pending","failed","error"))result.put(name,row.get(name));
        for(var pair:Map.of("linked","linked","lastSync","synced","lastAttempt","attempted").entrySet()){
            var stamp=(java.sql.Timestamp)row.get(pair.getValue());
            result.put(pair.getKey(),stamp==null?null:stamp.toInstant().toString());
        }
        return result;
    }

    private boolean permit(String bucket,int limit){
        return db.queryForObject("""
            insert into dear_life_pair_limit as l values(?,now(),1)
            on conflict(bucket) do update set
             attempts=case when l.starts<now()-interval '1 minute' then 1 else l.attempts+1 end,
             starts=case when l.starts<now()-interval '1 minute' then now() else l.starts end
            returning attempts
            """,Integer.class,bucket)<=limit;
    }
    @PostMapping("/pair")
    public ResponseEntity<?> pair(@AuthenticationPrincipal Jwt jwt,@RequestBody Map<String,Object> request,HttpServletRequest servlet){
        UUID account=user(jwt);
        if(!remote.enabled())return error(503,"unavailable");
        if(!permit("user:"+account,5)||!permit("ip:"+servlet.getRemoteAddr(),10))return error(429,"rate_limit");
        if(request.size()!=1||!(request.get("code") instanceof String code)||!code.matches("[a-f0-9]{20}"))
            return error(400,"invalid_code");
        if(!db.queryForList("select 1 from dear_life_link where account=? and state<>'revoked'",account).isEmpty())
            return error(409,"already_linked");
        try{
            JsonNode s=remote.post("pair",Map.of("account",account,"code",code));
            int saved=db.update("""
              insert into dear_life_link(account,connection_id,linked,zone,history,grants,state)
              values(?,?,?,?,?,?::jsonb,'active')
              on conflict(account) do update set connection_id=excluded.connection_id,linked=excluded.linked,
               zone=excluded.zone,history=excluded.history,grants=excluded.grants,state='active',
               attempted=null,synced=null,next_poll=now(),lease=null,request_id=null,finished=false,error=null
              where dear_life_link.state='revoked'
              """,account,UUID.fromString(s.get("connectionId").asString()),OffsetDateTime.parse(s.get("linked").asString()),
                ZoneId.of(s.get("timezone").asString()).getId(),s.get("history").asInt(),s.get("permissions").toString());
            if(saved!=1)return error(409,"pairing_uncertain");
            return ResponseEntity.ok(status(jwt));
        }catch(DearLifeClient.Failure e){
            return switch(e.status){
                case 400 -> error(400,"invalid_code");
                case 409 -> error(409,"already_linked");
                case 429 -> error(429,"rate_limit");
                default -> error(503,"pairing_uncertain");
            };
        }catch(RuntimeException e){return error(503,"pairing_uncertain");}
    }

    @PostMapping("/sync")
    public ResponseEntity<?> sync(@AuthenticationPrincipal Jwt jwt){
        if(!remote.enabled())return error(503,"unavailable");
        int count=db.update("""
            update dear_life_link set request_id=null,finished=false,next_poll=now(),lease=null
            where account=? and state='active' and (attempted is null or attempted<now()-interval '10 seconds')
            """,user(jwt));
        return count==1?ResponseEntity.ok(Map.of("queued",true)):error(409,"not_ready");
    }

    @PostMapping("/disconnect")
    public ResponseEntity<?> disconnect(@AuthenticationPrincipal Jwt jwt){
        UUID user=user(jwt);
        var links=db.queryForList("""
            update dear_life_link set state='revoking',lease=null,next_poll=now()
            where account=? and state<>'revoked' returning connection_id
            """,UUID.class,user);
        if(!links.isEmpty()){
            try{revoke(user,links.getFirst());}
            catch(DearLifeClient.Failure ex){return error(503,"revoking");}
        }
        return ResponseEntity.ok(Map.of("connected",false));
    }
    void revoke(UUID account,UUID connection){
        try{remote.post("revoke",identity(account,connection));}
        catch(DearLifeClient.Failure e){if(e.status!=403)throw e;}
        retire(account,connection);
    }
    void retire(UUID account,UUID connection){
        db.update("update dear_life_link set state='revoked',lease=null,error=null where account=? and connection_id=?",account,connection);
    }
}
