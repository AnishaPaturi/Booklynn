package com.readingsanctuary.api.phased;

import java.util.*;

import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

@RestController
@RequestMapping("/api/v1/reader-preferences")
public class ReaderPreferencesController {

    private final JdbcTemplate db;
    private final ObjectMapper json;

    public ReaderPreferencesController(JdbcTemplate db, ObjectMapper json) {
        this.db = db;
        this.json = json;
    }

    private UUID owner(Jwt jwt) {
        return UUID.fromString(jwt.getSubject());
    }

    @GetMapping
    @Transactional(readOnly = true)
    public Map<String, Object> getAll(@AuthenticationPrincipal Jwt jwt) {
        UUID userId = owner(jwt);
        var rows = db.query(
                "select scope_key, preferences_json::text, revision, updated_at from reader_preferences where user_id=?",
                (rs, i) -> Map.<String, Object>of(
                        "scopeKey", rs.getString(1),
                        "preferences", json.readTree(rs.getString(2)),
                        "revision", rs.getLong(3),
                        "updatedAt", rs.getObject(4)
                ),
                userId
        );
        Map<String, Object> byBook = new LinkedHashMap<>();
        Object global = null;
        long globalRevision = 0;
        for (var r : rows) {
            if ("global".equals(r.get("scopeKey"))) {
                global = r.get("preferences");
                globalRevision = ((Number) r.get("revision")).longValue();
            } else {
                byBook.put((String) r.get("scopeKey"), r);
            }
        }
        return Map.of(
                "global", global != null ? global : Collections.emptyMap(),
                "revision", globalRevision,
                "books", byBook
        );
    }

    public record SavePreferences(Long revision, JsonNode preferences) {}

    @PutMapping
    @Transactional
    public Map<String, Object> saveGlobal(@AuthenticationPrincipal Jwt jwt, @RequestBody SavePreferences body) {
        return saveScope(owner(jwt), "global", body);
    }

    @PutMapping("/books/{bookId}")
    @Transactional
    public Map<String, Object> saveBook(
            @AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId, @RequestBody SavePreferences body) {
        UUID userId = owner(jwt);
        Boolean owned = db.queryForObject(
                "select exists(select 1 from books where id=? and created_by=? and deleted_at is null)",
                Boolean.class, bookId, userId);
        if (!Boolean.TRUE.equals(owned)) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Book not found");
        return saveScope(userId, bookId.toString(), body);
    }

    @DeleteMapping("/books/{bookId}")
    @Transactional
    public Map<String, Object> clearBook(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId) {
        UUID userId = owner(jwt);
        db.update("delete from reader_preferences where user_id=? and scope_key=?", userId, bookId.toString());
        return Map.of("cleared", true);
    }

    private Map<String, Object> saveScope(UUID userId, String scopeKey, SavePreferences body) {
        if (body == null || body.preferences() == null || !body.preferences().isObject()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "preferences object is required");
        }
        String raw = body.preferences().toString();
        if (raw.length() > 131072) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Preferences payload too large");
        }
        db.queryForObject("select id from users where id=? for update", UUID.class, userId);
        var current = db.queryForList(
                "select revision from reader_preferences where user_id=? and scope_key=?",
                Long.class, userId, scopeKey);
        long rev = current.isEmpty() ? 0 : current.getFirst();
        if (body.revision() != null && body.revision() != rev && rev > 0) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Newer preferences exist on another device. Reload first.");
        }
        long nextRev = rev + 1;
        db.update("""
            insert into reader_preferences(user_id, scope_key, preferences_json, revision, updated_at)
            values (?, ?, ?::jsonb, ?, now())
            on conflict (user_id, scope_key)
            do update set preferences_json = excluded.preferences_json, revision = excluded.revision, updated_at = now()
            """, userId, scopeKey, raw, nextRev);
        return Map.of("scopeKey", scopeKey, "revision", nextRev, "preferences", body.preferences());
    }
}
