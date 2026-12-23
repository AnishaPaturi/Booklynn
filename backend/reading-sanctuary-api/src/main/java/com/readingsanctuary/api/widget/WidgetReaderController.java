package com.readingsanctuary.api.widget;

import java.util.*;
import org.springframework.http.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/v1/widgets/reader")
public class WidgetReaderController {

    private final JdbcTemplate db;
    private final WidgetTokenService tokens;

    public WidgetReaderController(
        JdbcTemplate db,
        WidgetTokenService tokens
    ) {
        this.db = db;
        this.tokens = tokens;
    }

    public record Preference(boolean enabled) {}

    public record Snapshot(
        String title,
        String bookId,
        String fileId,
        String format,
        int page,
        Integer totalPages,
        String excerpt,
        boolean darkTheme
    ) {}

    private boolean enabled(UUID user) {
        return Boolean.TRUE.equals(db.queryForObject("""
            SELECT EXISTS (
                SELECT 1 FROM widget_reader_preferences
                WHERE user_id = ? AND enabled = true
            )
            """, Boolean.class, user));
    }

    @GetMapping("/preferences")
    public ResponseEntity<Object> preferences(
        @AuthenticationPrincipal Jwt jwt
    ) {
        UUID user = UUID.fromString(jwt.getSubject());
        return ResponseEntity.ok()
            .cacheControl(CacheControl.noStore())
            .body(Map.of("enabled", enabled(user)));
    }

    @PutMapping("/preferences")
    @Transactional
    public ResponseEntity<Void> preferences(
        @AuthenticationPrincipal Jwt jwt,
        @RequestBody Preference request
    ) {
        UUID user = UUID.fromString(jwt.getSubject());

        db.update("""
            INSERT INTO widget_reader_preferences(user_id, enabled)
            VALUES (?, ?)
            ON CONFLICT(user_id)
            DO UPDATE SET enabled = excluded.enabled
            """, user, request.enabled());

        if (!request.enabled()) {
            db.update("""
                DELETE FROM widget_reader_snapshots
                WHERE user_id = ?
                """, user);
        }

        return ResponseEntity.noContent().build();
    }

    @PutMapping("/snapshot")
    @Transactional
    public ResponseEntity<Void> publish(
        @AuthenticationPrincipal Jwt jwt,
        @RequestBody Snapshot request
    ) {
        UUID user = UUID.fromString(jwt.getSubject());

        var preferences = db.queryForList("""
            SELECT enabled FROM widget_reader_preferences
            WHERE user_id = ? FOR UPDATE
            """, user);

        if (preferences.isEmpty() ||
            !Boolean.TRUE.equals(preferences.get(0).get("enabled"))) {
            return ResponseEntity.noContent().build();
        }

        if (request.title() == null ||
            request.title().length() > 300 ||
            request.bookId() == null ||
            request.bookId().isBlank() ||
            request.bookId().length() > 200 ||
            request.fileId() == null ||
            request.fileId().isBlank() ||
            request.fileId().length() > 200 ||
            !("PDF".equals(request.format()) ||
              "EPUB".equals(request.format())) ||
            request.page() < 1 ||
            (request.totalPages() != null &&
             request.totalPages() < request.page()) ||
            request.excerpt() == null ||
            request.excerpt().length() > 4000) {
            throw new ResponseStatusException(
                HttpStatus.BAD_REQUEST,
                "Invalid reader snapshot"
            );
        }

        db.update("""
            INSERT INTO widget_reader_snapshots(
                user_id, title, book_id, file_id, format,
                page_number, total_pages, excerpt, dark_theme
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(user_id) DO UPDATE SET
                title = excluded.title,
                book_id = excluded.book_id,
                file_id = excluded.file_id,
                format = excluded.format,
                page_number = excluded.page_number,
                total_pages = excluded.total_pages,
                excerpt = excluded.excerpt,
                dark_theme = excluded.dark_theme,
                updated_at = now()
            """,
            user, request.title(), request.bookId(),
            request.fileId(), request.format(), request.page(),
            request.totalPages(), request.excerpt(),
            request.darkTheme()
        );

        return ResponseEntity.noContent().build();
    }

    @GetMapping
    public ResponseEntity<Object> reader(
        @RequestHeader(
            value = "X-Widget-Token",
            required = false
        ) String token
    ) {
        UUID user = tokens.authenticate(token);

        var rows = db.queryForList("""
            SELECT s.title, s.book_id, s.file_id, s.format,
                   s.page_number, s.total_pages, s.excerpt,
                   s.dark_theme, s.updated_at
            FROM widget_reader_snapshots s
            JOIN widget_reader_preferences p
                ON p.user_id = s.user_id
            WHERE s.user_id = ? AND p.enabled = true
            """, user);

        Object body = rows.isEmpty()
            ? Map.of("available", false)
            : rows.get(0);

        return ResponseEntity.ok()
            .cacheControl(CacheControl.noStore())
            .body(body);
    }
}