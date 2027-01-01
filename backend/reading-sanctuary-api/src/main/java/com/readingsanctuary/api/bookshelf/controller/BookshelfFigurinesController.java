package com.readingsanctuary.api.bookshelf.controller;

import java.math.BigDecimal;
import java.util.*;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

import com.readingsanctuary.api.storage.db.DomainDatabaseRouter;

@RestController
@RequestMapping("/api/v1/shelves-studio")
public class BookshelfFigurinesController {

    private final JdbcTemplate db;
    private final DomainDatabaseRouter domainRouter;

    public BookshelfFigurinesController(JdbcTemplate db, DomainDatabaseRouter domainRouter) {
        this.db = db;
        this.domainRouter = domainRouter;
    }

    // Configurations describe reusable assets; they must not carry asset bytes.
    private static String boundedConfig(String value) {
        String config = Objects.requireNonNullElse(value, "{}");
        if (config.getBytes(java.nio.charset.StandardCharsets.UTF_8).length > 65536
                || config.toLowerCase(Locale.ROOT).contains("base64,")
                || config.toLowerCase(Locale.ROOT).contains("data:image/")
                || config.toLowerCase(Locale.ROOT).contains("data:application/")) {
            throw new org.springframework.web.server.ResponseStatusException(
                    org.springframework.http.HttpStatus.BAD_REQUEST,
                    "Save custom asset files locally; sync only configuration (up to 64 KiB).");
        }
        return config;
    }

    public record DecorationDto(UUID shelfId, Integer tierIndex, String decorationKey, String displayName,
                                boolean is3d, double positionX, double positionY, double scale,
                                double rotationDeg, String appearanceJson) {}

    @GetMapping("/{shelfId}/decorations")
    public List<Map<String, Object>> listDecorations(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID shelfId) {
        UUID userId = UUID.fromString(jwt.getSubject());
        return db.queryForList("""
            SELECT id, shelf_id, tier_index, decoration_key, display_name, is_3d,
                   position_x, position_y, scale, rotation_deg, appearance_json::text as appearance_json
              FROM shelf_decorations
             WHERE user_id = ? AND shelf_id = ?
             ORDER BY created_at
            """, userId, shelfId);
    }

    @PostMapping("/{shelfId}/decorations")
    public Map<String, Object> saveDecoration(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID shelfId,
            @RequestBody DecorationDto dto) {
        UUID userId = UUID.fromString(jwt.getSubject());
        UUID id = UUID.randomUUID();
        String appearance = boundedConfig(dto.appearanceJson());
        db.update("""
            INSERT INTO shelf_decorations (id, user_id, shelf_id, tier_index, decoration_key, display_name, is_3d, position_x, position_y, scale, rotation_deg, appearance_json)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?::jsonb)
            """, id, userId, shelfId, dto.tierIndex() != null ? dto.tierIndex() : 0,
                dto.decorationKey(), dto.displayName(), dto.is3d(),
                dto.positionX(), dto.positionY(), dto.scale() > 0 ? dto.scale() : 1.0, dto.rotationDeg(), appearance);
        return Map.of("id", id, "saved", true);
    }

    @DeleteMapping("/decorations/{id}")
    public Map<String, Object> deleteDecoration(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        UUID userId = UUID.fromString(jwt.getSubject());
        db.update("DELETE FROM shelf_decorations WHERE id = ? AND user_id = ?", id, userId);
        return Map.of("deleted", true);
    }

    public record FigurineDto(String shelfId, String characterName, String bookTitle, String authorName,
                              String seriesName, String appearanceDescription, Integer tierIndex,
                              double positionX, String pose, double scale, double rotationDeg,
                              String rigConfigJson, String instructionText, Integer expectedVersion) {}

    private UUID customShelfId(String shelfId) {
        if (shelfId == null || shelfId.startsWith("system:")) {
            return null;
        }
        try {
            return UUID.fromString(shelfId);
        } catch (IllegalArgumentException ex) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid shelf ID");
        }
    }

    private String systemShelfId(String shelfId) {
        if (shelfId == null || !shelfId.startsWith("system:")) {
            return null;
        }
        return switch (shelfId) {
            case "system:all", "system:currently_reading",
                 "system:want_to_read", "system:completed",
                 "system:dnf" -> shelfId;
            default -> throw new ResponseStatusException(
                HttpStatus.BAD_REQUEST, "Invalid system shelf");
        };
    }

    private void validateShelf(UUID userId, UUID shelfId) {
        if (shelfId != null && !Boolean.TRUE.equals(db.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM bookshelves WHERE id = ? AND user_id = ?)",
                Boolean.class, shelfId, userId))) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Shelf not found");
        }
    }

    @GetMapping("/figurines")
    public List<Map<String, Object>> listFigurines(@AuthenticationPrincipal Jwt jwt) {
        UUID userId = UUID.fromString(jwt.getSubject());
        return db.queryForList("""
            SELECT id, COALESCE(system_shelf_id, shelf_id::text) AS shelf_id, character_name, book_title, author_name, series_name,
                   appearance_description, tier_index, position_x, pose, scale, rotation_deg,
                   rig_config_json::text as rig_config_json, current_version, updated_at
              FROM figurine_profiles
             WHERE user_id = ?
             ORDER BY updated_at DESC
            """, userId);
    }

    @Transactional
    @PostMapping("/figurines")
    public Map<String, Object> createFigurine(@AuthenticationPrincipal Jwt jwt, @RequestBody FigurineDto dto) {
        UUID userId = UUID.fromString(jwt.getSubject());
        UUID customId = customShelfId(dto.shelfId());
        String systemId = systemShelfId(dto.shelfId());
        validateShelf(userId, customId);
        UUID id = UUID.randomUUID();
        int tier = dto.tierIndex() != null ? dto.tierIndex() : 0;
        String pose = Objects.requireNonNullElse(dto.pose(), "STANDING");
        String rig = boundedConfig(dto.rigConfigJson());
        db.update("""
            INSERT INTO figurine_profiles (id, user_id, shelf_id, system_shelf_id, character_name, book_title, author_name, series_name,
                appearance_description, tier_index, position_x, pose, scale, rotation_deg, rig_config_json, current_version)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?::jsonb, 1)
            """, id, userId, customId, systemId, dto.characterName(), dto.bookTitle(), dto.authorName(), dto.seriesName(),
                dto.appearanceDescription(), tier, dto.positionX(), pose, dto.scale() > 0 ? dto.scale() : 1.0,
                dto.rotationDeg(), rig);
        db.update("""
            INSERT INTO figurine_versions (figurine_id, version, instruction_text, rig_config_json, pose, tier_index, position_x)
            VALUES (?, 1, ?, ?::jsonb, ?, ?, ?)
            """, id, Objects.requireNonNullElse(dto.instructionText(), "Initial figurine"), rig, pose, tier, dto.positionX());
        return Map.of("id", id, "version", 1, "saved", true);
    }

    @Transactional
    @PutMapping("/figurines/{id}")
    public Map<String, Object> updateFigurine(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id, @RequestBody FigurineDto dto) {
        UUID userId = UUID.fromString(jwt.getSubject());
        UUID customId = customShelfId(dto.shelfId());
        String systemId = systemShelfId(dto.shelfId());
        validateShelf(userId, customId);
        Integer ver = db.queryForList(
                "SELECT current_version FROM figurine_profiles WHERE id = ? AND user_id = ? FOR UPDATE",
                Integer.class, id, userId).stream().findFirst()
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Figurine not found"));
        if (dto.expectedVersion() != null && !dto.expectedVersion().equals(ver)) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Figurine changed on another device");
        }
        int nextVer = ver + 1;
        int tier = dto.tierIndex() != null ? dto.tierIndex() : 0;
        String pose = Objects.requireNonNullElse(dto.pose(), "STANDING");
        String rig = boundedConfig(dto.rigConfigJson());
        db.update("""
            UPDATE figurine_profiles
               SET shelf_id = CASE WHEN ? THEN shelf_id ELSE ? END,
         system_shelf_id = CASE WHEN ? THEN system_shelf_id ELSE ? END,
                   character_name = COALESCE(?, character_name), book_title = COALESCE(?, book_title),
                   tier_index = ?, position_x = ?, pose = ?, scale = ?, rotation_deg = ?,
                   rig_config_json = ?::jsonb, current_version = ?, updated_at = CURRENT_TIMESTAMP
             WHERE id = ? AND user_id = ?
            """, dto.shelfId() == null, customId, dto.shelfId() == null, systemId, dto.characterName(), dto.bookTitle(), tier, dto.positionX(), pose, dto.scale() > 0 ? dto.scale() : 1.0,
                dto.rotationDeg(), rig, nextVer, id, userId);
        db.update("""
            INSERT INTO figurine_versions (figurine_id, version, instruction_text, rig_config_json, pose, tier_index, position_x)
            VALUES (?, ?, ?, ?::jsonb, ?, ?, ?)
            ON CONFLICT (figurine_id, version) DO NOTHING
            """, id, nextVer, Objects.requireNonNullElse(dto.instructionText(), "Updated"), rig, pose, tier, dto.positionX());
        return Map.of("id", id, "version", nextVer, "saved", true);
    }

    @Transactional
    @DeleteMapping("/figurines/{id}")
    public Map<String, Object> deleteFigurine(
            @AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        UUID userId = UUID.fromString(jwt.getSubject());
        // Idempotent, scoped to the authenticated owner. Versions cascade
        // from this one profile; identical collectibles remain untouched.
        db.update("DELETE FROM figurine_profiles WHERE id = ? AND user_id = ?", id, userId);
        return Map.of("deleted", true);
    }

    public record SpineJobRequest(String stage, String status, boolean editionVerified, String sourceLabel, BigDecimal confidence, boolean isDesignedFallback, String diagnosticsJson) {}

    @PostMapping("/books/{bookId}/spine-job")
    public Map<String, Object> recordSpineJob(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId, @RequestBody SpineJobRequest req) {
        UUID userId = UUID.fromString(jwt.getSubject());
        UUID id = UUID.randomUUID();
        String diag = boundedConfig(req.diagnosticsJson());
        db.update("""
            INSERT INTO spine_acquisition_jobs (id, user_id, book_id, stage, status, edition_verified, source_label, confidence, is_designed_fallback, diagnostics_json)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?::jsonb)
            """, id, userId, bookId, Objects.requireNonNullElse(req.stage(), "STAGE_D_DESIGNED"),
                Objects.requireNonNullElse(req.status(), "COMPLETED"),
                req.editionVerified(), req.sourceLabel(),
                Objects.requireNonNullElse(req.confidence(), BigDecimal.ONE),
                req.isDesignedFallback(), diag);
        domainRouter.mirrorAsync("visual_assets", """
            INSERT INTO spine_acquisition_jobs (id, user_id, book_id, stage, status, edition_verified, source_label, confidence, is_designed_fallback, diagnostics_json)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?::jsonb)
            """, id, userId, bookId, Objects.requireNonNullElse(req.stage(), "STAGE_D_DESIGNED"),
                Objects.requireNonNullElse(req.status(), "COMPLETED"),
                req.editionVerified(), req.sourceLabel(),
                Objects.requireNonNullElse(req.confidence(), BigDecimal.ONE),
                req.isDesignedFallback(), diag);
        return Map.of("id", id, "saved", true);
    }
}
