package com.readingsanctuary.api.user.controller;

import java.util.*;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

import com.readingsanctuary.api.storage.db.DomainDatabaseRouter;

@RestController
@RequestMapping("/api/v1")
public class FolderScanAndJobsController {

    private final JdbcTemplate db;
    private final DomainDatabaseRouter domainRouter;

    public FolderScanAndJobsController(JdbcTemplate db, DomainDatabaseRouter domainRouter) {
        this.db = db;
        this.domainRouter = domainRouter;
    }

    public record FolderConfigRequest(String folderUri, String displayName, String platform, boolean includeHidden, boolean autoScan) {}

    @GetMapping("/library/folders")
    public List<Map<String, Object>> listFolders(@AuthenticationPrincipal Jwt jwt) {
        UUID userId = UUID.fromString(jwt.getSubject());
        return db.queryForList("""
            SELECT id, folder_uri, display_name, platform, include_hidden, auto_scan, last_scanned_at, created_at
              FROM folder_watch_configs
             WHERE user_id = ?
             ORDER BY created_at DESC
            """, userId);
    }

    @PostMapping("/library/folders")
    public Map<String, Object> saveFolder(@AuthenticationPrincipal Jwt jwt, @RequestBody FolderConfigRequest req) {
        UUID userId = UUID.fromString(jwt.getSubject());
        UUID id = UUID.randomUUID();
        db.update("""
            INSERT INTO folder_watch_configs (id, user_id, folder_uri, display_name, platform, include_hidden, auto_scan)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT (user_id, folder_uri) DO UPDATE SET
                display_name = EXCLUDED.display_name,
                include_hidden = EXCLUDED.include_hidden,
                auto_scan = EXCLUDED.auto_scan
            """, id, userId, req.folderUri(), req.displayName(),
                Objects.requireNonNullElse(req.platform(), "UNKNOWN"), req.includeHidden(), req.autoScan());
        return Map.of("saved", true, "folderUri", req.folderUri());
    }

    @DeleteMapping("/library/folders/{id}")
    public Map<String, Object> removeFolder(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        UUID userId = UUID.fromString(jwt.getSubject());
        db.update("DELETE FROM folder_watch_configs WHERE id = ? AND user_id = ?", id, userId);
        return Map.of("removed", true);
    }

    @GetMapping("/settings/profiles")
    public List<Map<String, Object>> getAllSettings(@AuthenticationPrincipal Jwt jwt) {
        UUID userId = UUID.fromString(jwt.getSubject());
        return db.queryForList("""
            SELECT category, settings_json::text as settings_json, revision, updated_at
              FROM user_settings_profiles
             WHERE user_id = ?
             ORDER BY category
            """, userId);
    }

    public record SettingsProfileRequest(String settingsJson) {}

    @PutMapping("/settings/profiles/{category}")
    public Map<String, Object> saveSettingsCategory(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable String category,
            @RequestBody SettingsProfileRequest req) {
        UUID userId = UUID.fromString(jwt.getSubject());
        String jsonStr = Objects.requireNonNullElse(req.settingsJson(), "{}");
        db.update("""
            INSERT INTO user_settings_profiles (user_id, category, settings_json, revision, updated_at)
            VALUES (?, ?, ?::jsonb, 1, CURRENT_TIMESTAMP)
            ON CONFLICT (user_id, category) DO UPDATE SET
                settings_json = EXCLUDED.settings_json,
                revision = user_settings_profiles.revision + 1,
                updated_at = CURRENT_TIMESTAMP
            """, userId, category, jsonStr);
        domainRouter.mirrorAsync("preferences", """
            INSERT INTO user_settings_profiles (user_id, category, settings_json, revision, updated_at)
            VALUES (?, ?, ?::jsonb, 1, CURRENT_TIMESTAMP)
            ON CONFLICT (user_id, category) DO UPDATE SET
                settings_json = EXCLUDED.settings_json,
                revision = user_settings_profiles.revision + 1,
                updated_at = CURRENT_TIMESTAMP
            """, userId, category, jsonStr);
        return Map.of("category", category, "saved", true);
    }

    @DeleteMapping("/settings/profiles/{category}")
    public Map<String, Object> resetSettingsCategory(@AuthenticationPrincipal Jwt jwt, @PathVariable String category) {
        UUID userId = UUID.fromString(jwt.getSubject());
        db.update("DELETE FROM user_settings_profiles WHERE user_id = ? AND category = ?", userId, category);
        return Map.of("category", category, "reset", true);
    }
}
