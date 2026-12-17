package com.readingsanctuary.api.book.controller;

import java.util.*;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

import com.readingsanctuary.api.storage.db.DomainDatabaseRouter;

@RestController
@RequestMapping("/api/v1/series")
public class SeriesAndDiscoverController {

    private final JdbcTemplate db;
    private final DomainDatabaseRouter domainRouter;

    public SeriesAndDiscoverController(JdbcTemplate db, DomainDatabaseRouter domainRouter) {
        this.db = db;
        this.domainRouter = domainRouter;
    }

    @GetMapping("/details")
    public Map<String, Object> details(
            @AuthenticationPrincipal Jwt jwt,
            @RequestParam String name,
            @RequestParam(required = false) String author) {
        UUID userId = UUID.fromString(jwt.getSubject());
        String norm = name.toLowerCase(Locale.ROOT).replaceAll("[^a-z0-9]+", "-");
        var metaList = db.queryForList("""
            SELECT id, series_name, primary_author, description, total_planned_books, status, verified
              FROM book_series_metadata
             WHERE normalized_name = ?
             ORDER BY updated_at DESC LIMIT 1
            """, norm);

        var owned = db.queryForList("""
            SELECT id, title, reading_status::text as reading_status, cover_storage_key, series
              FROM books
             WHERE created_by = ? AND deleted_at IS NULL
               AND (LOWER(COALESCE(series, '')) = LOWER(?) OR LOWER(title) = LOWER(?))
            """, userId, name, name);

        if (metaList.isEmpty()) {
            return Map.of("found", false, "seriesName", name, "ownedBooks", owned, "entries", List.of());
        }
        var meta = metaList.getFirst();
        UUID seriesId = (UUID) meta.get("id");
        var entries = db.queryForList("""
            SELECT id, book_id, title, author, isbn, entry_type, series_position,
                   publication_order, recommended_order, chronological_order,
                   publication_date, cover_url, is_upcoming
              FROM book_series_entries
             WHERE series_id = ?
             ORDER BY COALESCE(publication_order, 9999), COALESCE(series_position, 9999), title
            """, seriesId);

        return Map.of(
                "found", true,
                "series", meta,
                "entries", entries,
                "ownedBooks", owned
        );
    }

    public record FollowRequest(String followType, String targetKey, String displayName, Boolean notifyReleases) {}

    @GetMapping("/follows")
    public List<Map<String, Object>> listFollows(@AuthenticationPrincipal Jwt jwt) {
        UUID userId = UUID.fromString(jwt.getSubject());
        return db.queryForList("""
            SELECT id, follow_type, target_key, display_name, notify_releases, created_at
              FROM followed_series_authors
             WHERE user_id = ?
             ORDER BY created_at DESC
            """, userId);
    }

    @PostMapping("/follows")
    public Map<String, Object> follow(@AuthenticationPrincipal Jwt jwt, @RequestBody FollowRequest req) {
        UUID userId = UUID.fromString(jwt.getSubject());
        String type = req.followType() != null ? req.followType().toUpperCase(Locale.ROOT) : "SERIES";
        boolean notify = req.notifyReleases() == null || req.notifyReleases();
        db.update("""
            INSERT INTO followed_series_authors (user_id, follow_type, target_key, display_name, notify_releases)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT (user_id, follow_type, target_key) DO UPDATE SET
                display_name = EXCLUDED.display_name,
                notify_releases = EXCLUDED.notify_releases
            """, userId, type, req.targetKey(), req.displayName(), notify);

        domainRouter.mirrorAsync("catalogue", """
            INSERT INTO followed_series_authors (user_id, follow_type, target_key, display_name, notify_releases)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT (user_id, follow_type, target_key) DO UPDATE SET
                notify_releases = EXCLUDED.notify_releases
            """, userId, type, req.targetKey(), req.displayName(), notify);

        return Map.of("followed", true, "targetKey", req.targetKey());
    }

    @DeleteMapping("/follows/{id}")
    public Map<String, Object> unfollow(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        UUID userId = UUID.fromString(jwt.getSubject());
        db.update("DELETE FROM followed_series_authors WHERE id = ? AND user_id = ?", id, userId);
        return Map.of("deleted", true);
    }
}
