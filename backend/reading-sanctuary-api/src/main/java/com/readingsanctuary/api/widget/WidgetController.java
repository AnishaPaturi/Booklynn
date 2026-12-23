package com.readingsanctuary.api.widget;

import java.util.*;
import org.springframework.http.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

import com.readingsanctuary.api.book.service.BookService;
import com.readingsanctuary.api.audiobook.service.AudiobookSyncService;
import com.readingsanctuary.api.audiobook.service.AudiobookProgressSyncService;

@RestController
@RequestMapping("/api/v1/widgets")
public class WidgetController {

    private final WidgetTokenService tokens;
    private final BookService books;
    private final AudiobookSyncService audiobooks;
    private final AudiobookProgressSyncService progress;
    private final JdbcTemplate db;

    public WidgetController(
        WidgetTokenService tokens,
        BookService books,
        AudiobookSyncService audiobooks,
        AudiobookProgressSyncService progress,
        JdbcTemplate db
    ) {
        this.tokens = tokens;
        this.books = books;
        this.audiobooks = audiobooks;
        this.progress = progress;
        this.db = db;
    }

    public record TokenRequest(String deviceName) {}

    private ResponseEntity<Object> privateResponse(Object body) {
        return ResponseEntity.ok()
            .cacheControl(CacheControl.noStore())
            .body(body);
    }

    @PostMapping("/tokens")
    public ResponseEntity<Object> issue(
        @AuthenticationPrincipal Jwt jwt,
        @RequestBody TokenRequest request
    ) {
        return privateResponse(tokens.issue(
            UUID.fromString(jwt.getSubject()),
            request.deviceName()
        ));
    }

    @GetMapping("/tokens")
    public ResponseEntity<Object> listTokens(
        @AuthenticationPrincipal Jwt jwt
    ) {
        return privateResponse(db.queryForList("""
            SELECT id, device_name, created_at,
                   expires_at, revoked_at
            FROM widget_access_tokens
            WHERE user_id = ?
            ORDER BY created_at DESC
            """, UUID.fromString(jwt.getSubject())));
    }

    @DeleteMapping("/tokens/{id}")
    public ResponseEntity<Void> revoke(
        @AuthenticationPrincipal Jwt jwt,
        @PathVariable UUID id
    ) {
        tokens.revoke(UUID.fromString(jwt.getSubject()), id);
        return ResponseEntity.noContent().build();
    }

    @GetMapping("/library")
    public ResponseEntity<Object> library(
        @RequestHeader(value = "X-Widget-Token",
                       required = false) String token
    ) {
        UUID userId = tokens.authenticate(token);

        var items = books.getAllBooks(userId).stream()
            .limit(100)
            .map(book -> {
                Map<String, Object> item = new LinkedHashMap<>();
                item.put("id", book.id());
                item.put("title", book.title());
                item.put("author", book.author());
                item.put("readingStatus", book.readingStatus());
                item.put("currentPage", book.currentPage());
                item.put("totalPages", book.totalPages());
                item.put("hasCover", book.hasCover());
                item.put("updatedAt", book.updatedAt());
                return item;
            }).toList();

        return privateResponse(items);
    }

    @GetMapping("/audiobooks")
    public ResponseEntity<Object> listening(
        @RequestHeader(value = "X-Widget-Token",
                       required = false) String token
    ) {
        UUID userId = tokens.authenticate(token);
        List<Map<String, Object>> items = new ArrayList<>();

        for (var book : audiobooks.getUserAudiobooks(userId)) {
            var saved = progress.getProgress(userId, book.id());

            if (saved.isEmpty()) continue;

            var position = saved.get();

            if (Boolean.TRUE.equals(position.completed())) continue;

            Map<String, Object> item = new LinkedHashMap<>();
            item.put("id", book.id());
            item.put("title", book.title());
            item.put("author", book.author());
            item.put("narrator", book.narrator());
            item.put("positionMs", position.positionMs());
            item.put("totalDurationMs", book.totalDurationMs());
            item.put("lastListenedAt", position.lastListenedAt());
            items.add(item);
        }

        return privateResponse(items);
    }

    @GetMapping("/voice-notes")
    public ResponseEntity<Object> voiceNotes(
        @RequestHeader(value = "X-Widget-Token",
                       required = false) String token
    ) {
        UUID userId = tokens.authenticate(token);

        return privateResponse(db.queryForList("""
            SELECT v.id, v.book_id, v.title,
                   v.duration_ms, v.created_at
            FROM voice_notes v
            JOIN books b ON b.id = v.book_id
            WHERE v.user_id = ?
              AND b.created_by = ?
              AND b.deleted_at IS NULL
            ORDER BY v.created_at DESC
            LIMIT 10
            """, userId, userId));
    }
}
