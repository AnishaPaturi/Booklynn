package com.readingsanctuary.api;

import com.readingsanctuary.api.book.service.BookService;
import com.readingsanctuary.api.book.dto.CreateBookRequest;
import com.readingsanctuary.api.user.service.UserService;
import java.util.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import tools.jackson.databind.ObjectMapper;

@RestController
@RequestMapping("/api/v1/setup")
public class ReaderSetupController {
    private final JdbcTemplate db;
    private final BookService books;
    private final UserService users;
    private final ObjectMapper json;
    public ReaderSetupController(JdbcTemplate db, BookService books, UserService users, ObjectMapper json) {
        this.db=db;
        this.books=books;
        this.users=users;
        this.json=json;
    }
    public record State(long revision, int step, boolean complete, Map<String,String> answers) {}
    private UUID owner(Jwt jwt) { return UUID.fromString(jwt.getSubject()); }

    @GetMapping
    public State get(@AuthenticationPrincipal Jwt jwt) {
        return db.query("select * from reader_setup where user_id=?", (rs,i) ->
            new State(rs.getLong("revision"),rs.getInt("step"),rs.getBoolean("complete"),
                json.readValue(rs.getString("answers"),new tools.jackson.core.type.TypeReference<Map<String,String>>(){})),
            owner(jwt)).stream().findFirst().orElse(new State(0,1,false,Map.of()));
    }

    @GetMapping("/available")
    public boolean available(@AuthenticationPrincipal Jwt jwt,@RequestParam String name) {
        return name.matches("[a-z0-9_]{3,24}") && !db.queryForObject(
            "select exists(select 1 from reader_setup where username=? and user_id<>?)",Boolean.class,name,owner(jwt));
    }

    @PutMapping
    @Transactional
    public State save(@AuthenticationPrincipal Jwt jwt,@RequestBody State state) {
        UUID id=owner(jwt);
        db.update("insert into reader_setup(user_id) values (?) on conflict do nothing",id);
        db.queryForObject("select revision from reader_setup where user_id=? for update",Long.class,id);
        State old=get(jwt);
        if(old.complete() || old.revision()!=state.revision()) throw new ResponseStatusException(HttpStatus.CONFLICT);
        var a=state.answers();
        if(a==null || a.size()>50 || a.entrySet().stream().anyMatch(e->e.getKey().length()>32 || e.getValue()==null || e.getValue().length()>500))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        int step=state.step();
        String title=a.getOrDefault("title","").trim();
        int next=switch(old.step()) {
            case 3 -> a.containsKey("goal")?4:5;
            case 15 -> title.isEmpty()?17:16;
            default -> old.step()+1;
        };
        if(step<1 || step>24 || step>next || (state.complete() && (old.step()<23 || step<23 || step>24)))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        String name=a.getOrDefault("username","").trim();
        if(!name.isEmpty() && !available(jwt,name)) throw new ResponseStatusException(HttpStatus.CONFLICT);
        try {
            db.update("update reader_setup set revision=revision+1,step=?,complete=?,answers=?::jsonb,username=?,updated_at=now() where user_id=?",
                step,state.complete(),json.writeValueAsString(a),name.isEmpty()?null:name,id);
        } catch(org.springframework.dao.DuplicateKeyException ex) {
            throw new ResponseStatusException(HttpStatus.CONFLICT);
        }
        if(state.complete()) {
            String display=a.getOrDefault("display","").trim();
            if(display.isEmpty() || display.length()>100 || a.getOrDefault("avatar","").isBlank() || a.getOrDefault("path","").isBlank())
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
            users.updateProfile(id,display);
            if(!title.isEmpty()) {
                String status=a.getOrDefault("status","TO_READ");
                String author=a.getOrDefault("author","").trim();
                if(author.isEmpty() || a.getOrDefault("isbn","").length()>20 ||
                    !Set.of("TO_READ","CURRENTLY_READING","COMPLETED","DNF").contains(status))
                    throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
                books.createBook(new CreateBookRequest(title,"By "+author,null,null,null,a.get("isbn"),
                    null,null,null,null,null,null,null,null,null,null,status,null,null,null,null,null,author,null),id);
            }
        }
        return get(jwt);
    }
}
