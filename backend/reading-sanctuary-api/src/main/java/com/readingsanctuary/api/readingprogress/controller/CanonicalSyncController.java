package com.readingsanctuary.api.readingprogress.controller;

import java.math.BigDecimal;
import java.util.*;

import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.storage.db.DomainDatabaseRouter;

/**
 * Unified 5-mode canonical reading position sync (PDF, EPUB, AUDIOBOOK, TTS, AI_MULTI_VOICE)
 * plus edition alignment metadata & manual timestamp offset overrides.
 */
@RestController
@RequestMapping("/api/v1/sync/canonical")
public class CanonicalSyncController {

    private final JdbcTemplate db;
    private final DomainDatabaseRouter domainRouter;

    public CanonicalSyncController(JdbcTemplate db, DomainDatabaseRouter domainRouter) {
        this.db = db;
        this.domainRouter = domainRouter;
    }

    public record CanonicalPositionRequest(
            String editionId,
            UUID readingSessionId,
            String chapterId,
            Integer chapterIndex,
            BigDecimal chapterFraction,
            String paragraphId,
            String sentenceId,
            Integer wordOffset,
            String textAnchor,
            Integer pdfPage,
            String pdfCoordsJson,
            String epubCfi,
            Long audioTimestampMs,
            String ttsSegmentId,
            String multivoiceSegmentId,
            BigDecimal overallPercentage,
            Boolean intentionalBackward,
            String lastActiveMode,
            String deviceId,
            BigDecimal alignmentConfidence,
            String compatibilityStatus,
            Long expectedVersion
    ) {}

    @GetMapping("/{bookId}")
    public Map<String, Object> getPosition(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId) {
        UUID userId = UUID.fromString(jwt.getSubject());
        var rows = db.queryForList("""
            SELECT id, user_id, book_id, edition_id, reading_session_id, chapter_id, chapter_index, chapter_fraction,
                   paragraph_id, sentence_id, word_offset, text_anchor, pdf_page, pdf_coords_json::text as pdf_coords_json,
                   epub_cfi, audio_timestamp_ms, tts_segment_id, multivoice_segment_id,
                   overall_percentage, furthest_percentage, last_active_mode, device_id,
                   alignment_confidence, compatibility_status, version, updated_at
              FROM canonical_reading_positions
             WHERE user_id = ? AND book_id = ?
            """, userId, bookId);
        if (rows.isEmpty()) {
            return Map.of("bookId", bookId, "exists", false, "overallPercentage", 0, "furthestPercentage", 0, "version", 0);
        }
        var out = new LinkedHashMap<>(rows.getFirst());
        out.put("exists", true);
        return out;
    }

    @PutMapping("/{bookId}")
    @Transactional
    public Map<String, Object> upsertPosition(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @RequestBody CanonicalPositionRequest req) {
        UUID userId = UUID.fromString(jwt.getSubject());
        requireBookOwner(jwt, bookId);
        // Serialize updates for this user/book, including the first insert.
        db.queryForList("SELECT pg_advisory_xact_lock(hashtextextended(?, 0))",
                userId.toString() + ":" + bookId.toString());
        var existingRows = db.queryForList(
                "SELECT overall_percentage, furthest_percentage, version, audio_timestamp_ms, chapter_index, chapter_id, chapter_fraction, alignment_confidence, compatibility_status FROM canonical_reading_positions WHERE user_id = ? AND book_id = ?",
                userId, bookId);

        BigDecimal incomingPct = req.overallPercentage() != null ? req.overallPercentage() : BigDecimal.ZERO;
        if (incomingPct.signum() < 0 || incomingPct.compareTo(BigDecimal.valueOf(100)) > 0) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid progress percentage");
        }
        if (req.chapterFraction() != null && (req.chapterFraction().signum() < 0 ||
                req.chapterFraction().compareTo(BigDecimal.ONE) >= 0)) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid chapter fraction");
        }
        BigDecimal furthest = incomingPct;
        long nextVersion = 1L;
        if (!existingRows.isEmpty()) {
            var existing = existingRows.getFirst();
            long curVer = ((Number) existing.get("version")).longValue();
            if (req.expectedVersion() != null && req.expectedVersion() < curVer) {
                throw new ResponseStatusException(HttpStatus.CONFLICT, "Stale canonical position version");
            }
            BigDecimal previous = (BigDecimal) existing.get("overall_percentage");
            if (req.overallPercentage() == null ||
                    (previous != null && compareProgress(req, existing, incomingPct, previous) < 0
                    && !Boolean.TRUE.equals(req.intentionalBackward()))) {
                return getPosition(jwt, bookId);
            }
            BigDecimal prevFurthest = (BigDecimal) existing.get("furthest_percentage");
            if (prevFurthest != null && prevFurthest.compareTo(furthest) > 0) {
                furthest = prevFurthest;
            }
            nextVersion = curVer + 1L;
        }

        String mode = req.lastActiveMode() != null ? req.lastActiveMode().toUpperCase(Locale.ROOT) : "EPUB";
        int chapterIdx = req.chapterIndex() != null ? req.chapterIndex() :
                existingRows.isEmpty() || existingRows.getFirst().get("chapter_index") == null
                        ? 0 : ((Number) existingRows.getFirst().get("chapter_index")).intValue();
        int wordOffset = req.wordOffset() != null ? req.wordOffset() : 0;
        long audioMs = req.audioTimestampMs() != null ? req.audioTimestampMs() :
                existingRows.isEmpty() || existingRows.getFirst().get("audio_timestamp_ms") == null
                        ? 0L : ((Number) existingRows.getFirst().get("audio_timestamp_ms")).longValue();
        BigDecimal conf = req.alignmentConfidence() != null ? req.alignmentConfidence() : BigDecimal.ONE;
        String compat = req.compatibilityStatus() != null ? req.compatibilityStatus() : "ALIGNED";
        String coordsJson = req.pdfCoordsJson() != null ? req.pdfCoordsJson() : "{}";

        db.update("""
            INSERT INTO canonical_reading_positions (
                user_id, book_id, edition_id, reading_session_id, chapter_id, chapter_index, chapter_fraction,
                paragraph_id, sentence_id, word_offset, text_anchor, pdf_page, pdf_coords_json,
                epub_cfi, audio_timestamp_ms, tts_segment_id, multivoice_segment_id,
                overall_percentage, furthest_percentage, last_active_mode, device_id,
                alignment_confidence, compatibility_status, version, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?::jsonb, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, CURRENT_TIMESTAMP)
            ON CONFLICT (user_id, book_id) DO UPDATE SET
                edition_id = COALESCE(EXCLUDED.edition_id, canonical_reading_positions.edition_id),
                reading_session_id = COALESCE(EXCLUDED.reading_session_id, canonical_reading_positions.reading_session_id),
                chapter_id = EXCLUDED.chapter_id,
                chapter_index = EXCLUDED.chapter_index,
                chapter_fraction = EXCLUDED.chapter_fraction,
                paragraph_id = COALESCE(EXCLUDED.paragraph_id, canonical_reading_positions.paragraph_id),
                sentence_id = COALESCE(EXCLUDED.sentence_id, canonical_reading_positions.sentence_id),
                word_offset = EXCLUDED.word_offset,
                text_anchor = EXCLUDED.text_anchor,
                pdf_page = COALESCE(EXCLUDED.pdf_page, canonical_reading_positions.pdf_page),
                pdf_coords_json = COALESCE(EXCLUDED.pdf_coords_json, canonical_reading_positions.pdf_coords_json),
                epub_cfi = COALESCE(EXCLUDED.epub_cfi, canonical_reading_positions.epub_cfi),
                audio_timestamp_ms = EXCLUDED.audio_timestamp_ms,
                tts_segment_id = COALESCE(EXCLUDED.tts_segment_id, canonical_reading_positions.tts_segment_id),
                multivoice_segment_id = COALESCE(EXCLUDED.multivoice_segment_id, canonical_reading_positions.multivoice_segment_id),
                overall_percentage = EXCLUDED.overall_percentage,
                furthest_percentage = GREATEST(canonical_reading_positions.furthest_percentage, EXCLUDED.furthest_percentage),
                last_active_mode = EXCLUDED.last_active_mode,
                device_id = COALESCE(EXCLUDED.device_id, canonical_reading_positions.device_id),
                alignment_confidence = EXCLUDED.alignment_confidence,
                compatibility_status = EXCLUDED.compatibility_status,
                version = EXCLUDED.version,
                updated_at = CURRENT_TIMESTAMP
            """, userId, bookId, req.editionId(), req.readingSessionId(), req.chapterId(), chapterIdx, req.chapterFraction(),
                req.paragraphId(), req.sentenceId(), wordOffset, req.textAnchor(), req.pdfPage(), coordsJson,
                req.epubCfi(), audioMs, req.ttsSegmentId(), req.multivoiceSegmentId(),
                incomingPct, furthest, mode, req.deviceId(), conf, compat, nextVersion);

        domainRouter.mirrorAsync("reading_progress", """
            INSERT INTO canonical_reading_positions (
                user_id, book_id, edition_id, chapter_id, chapter_index, chapter_fraction, text_anchor, pdf_page, epub_cfi,
                audio_timestamp_ms, overall_percentage, furthest_percentage, last_active_mode,
                alignment_confidence, compatibility_status, version, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, CURRENT_TIMESTAMP)
            ON CONFLICT (user_id, book_id) DO UPDATE SET
                chapter_id = EXCLUDED.chapter_id,
                chapter_index = EXCLUDED.chapter_index,
                chapter_fraction = EXCLUDED.chapter_fraction,
                text_anchor = EXCLUDED.text_anchor,
                pdf_page = EXCLUDED.pdf_page,
                epub_cfi = EXCLUDED.epub_cfi,
                audio_timestamp_ms = EXCLUDED.audio_timestamp_ms,
                overall_percentage = EXCLUDED.overall_percentage,
                furthest_percentage = GREATEST(canonical_reading_positions.furthest_percentage, EXCLUDED.furthest_percentage),
                last_active_mode = EXCLUDED.last_active_mode,
                version = EXCLUDED.version,
                updated_at = CURRENT_TIMESTAMP
            WHERE canonical_reading_positions.version < EXCLUDED.version
            """, userId, bookId, req.editionId(), req.chapterId(), chapterIdx, req.chapterFraction(), req.textAnchor(),
                req.pdfPage(), req.epubCfi(), audioMs, incomingPct, furthest, mode, conf, compat, nextVersion);

        return getPosition(jwt, bookId);
    }

    private static int compareProgress(CanonicalPositionRequest req, Map<String, Object> existing,
            BigDecimal incoming, BigDecimal previous) {
        BigDecimal threshold = new BigDecimal("0.9");
        if ("ALIGNED".equals(req.compatibilityStatus()) &&
                "ALIGNED".equals(existing.get("compatibility_status")) &&
                req.alignmentConfidence() != null && req.alignmentConfidence().compareTo(threshold) >= 0 &&
                existing.get("alignment_confidence") instanceof BigDecimal confidence &&
                confidence.compareTo(threshold) >= 0) {
            String a = req.chapterId();
            Object b = existing.get("chapter_id");
            if (a != null && b instanceof String priorId &&
                    a.matches("chapter:[1-9][0-9]*") && priorId.matches("chapter:[1-9][0-9]*")) {
                int order = new java.math.BigInteger(a.substring(8))
                        .compareTo(new java.math.BigInteger(priorId.substring(8)));
                if (order != 0) return order;
                if (req.chapterFraction() != null && existing.get("chapter_fraction") instanceof BigDecimal fraction) {
                    return req.chapterFraction().compareTo(fraction);
                }
            }
        }
        return incoming.compareTo(previous);
    }

    private void requireBookOwner(Jwt jwt, UUID bookId) {
        if (jwt == null) throw new ResponseStatusException(HttpStatus.UNAUTHORIZED);
        UUID userId = UUID.fromString(jwt.getSubject());
        Boolean owned = db.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM books WHERE id = ? AND created_by = ?)",
                Boolean.class, bookId, userId);
        if (!Boolean.TRUE.equals(owned)) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Book not found");
        }
    }

    @GetMapping("/{bookId}/alignment")
    public List<Map<String, Object>> getAlignments(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId) {
        requireBookOwner(jwt, bookId);
        return db.queryForList("""
            SELECT source_format, target_format, alignment_status, confidence, anchors_json::text as anchors_json, manual_offset_ms, updated_at
              FROM edition_alignment_maps
             WHERE book_id = ?
            """, bookId);
    }

    public record AlignmentRequest(String sourceFormat, String targetFormat, String status, BigDecimal confidence, String anchorsJson, Long manualOffsetMs) {}

    @PutMapping("/{bookId}/alignment")
    public Map<String, Object> saveAlignment(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId, @RequestBody AlignmentRequest req) {
        requireBookOwner(jwt, bookId);
        db.update("""
            INSERT INTO edition_alignment_maps (book_id, source_format, target_format, alignment_status, confidence, anchors_json, manual_offset_ms, updated_at)
            VALUES (?, ?, ?, ?, ?, ?::jsonb, ?, CURRENT_TIMESTAMP)
            ON CONFLICT (book_id, source_format, target_format) DO UPDATE SET
                alignment_status = EXCLUDED.alignment_status,
                confidence = EXCLUDED.confidence,
                anchors_json = EXCLUDED.anchors_json,
                manual_offset_ms = EXCLUDED.manual_offset_ms,
                updated_at = CURRENT_TIMESTAMP
            """, bookId, req.sourceFormat(), req.targetFormat(),
                Objects.requireNonNullElse(req.status(), "READY"),
                Objects.requireNonNullElse(req.confidence(), BigDecimal.ONE),
                Objects.requireNonNullElse(req.anchorsJson(), "[]"),
                Objects.requireNonNullElse(req.manualOffsetMs(), 0L));
        return Map.of("saved", true, "bookId", bookId);
    }
}
