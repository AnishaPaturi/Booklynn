package com.readingsanctuary.api.phased;

import java.sql.Timestamp;
import java.time.OffsetDateTime;
import java.util.*;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import tools.jackson.databind.ObjectMapper;

@RestController
@RequestMapping("/api/v1/journal")
public class JournalController {

    private final JdbcTemplate db;
    private final ObjectMapper json;

    public JournalController(JdbcTemplate db, ObjectMapper json) {
        this.db = db;
        this.json = json;
    }

    private UUID owner(Jwt jwt) {
        return UUID.fromString(jwt.getSubject());
    }

    private void requireBookOwned(UUID userId, UUID bookId) {
        Boolean exists = db.queryForObject(
                "select exists(select 1 from books where id=? and created_by=? and deleted_at is null)",
                Boolean.class, bookId, userId
        );
        if (!Boolean.TRUE.equals(exists)) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Book not found");
        }
    }

    @GetMapping
    @Transactional(readOnly = true)
    public Map<String, Object> summary(@AuthenticationPrincipal Jwt jwt) {
        UUID userId = owner(jwt);
        var bookCounts = db.queryForList("""
            select b.id as book_id,
                   (select count(*) from bookmarks bm where bm.book_id = b.id) as bookmarks_count,
                   (select count(*) from book_highlights h where h.book_id = b.id) as highlights_count,
                   (select count(*) from annotations a where a.book_id = b.id and a.user_id = ?) as annotations_count,
                   (select count(*) from voice_notes v where v.book_id = b.id and v.user_id = ?) as voice_notes_count,
                   (select count(*) from book_notes n where n.book_id = b.id) as notes_count,
                   (select count(*) from illustrated_reviews ir where ir.book_id = b.id and ir.user_id = ? and ir.is_deleted = false) as reviews_count,
                   greatest(
                       coalesce((select max(updated_at) from bookmarks bm where bm.book_id = b.id), b.updated_at),
                       coalesce((select max(updated_at) from book_highlights h where h.book_id = b.id), b.updated_at),
                       coalesce((select max(updated_at) from annotations a where a.book_id = b.id and a.user_id = ?), b.updated_at),
                       coalesce((select max(updated_at) from voice_notes v where v.book_id = b.id and v.user_id = ?), b.updated_at),
                       coalesce((select max(updated_at) from book_notes n where n.book_id = b.id), b.updated_at),
                       coalesce((select max(updated_at) from illustrated_reviews ir where ir.book_id = b.id and ir.user_id = ? and ir.is_deleted = false), b.updated_at)
                   ) as last_journal_at
              from books b
             where b.created_by = ? and b.deleted_at is null
            """, userId, userId, userId, userId, userId, userId, userId);

        var recentBookmarks = db.queryForList("""
            select bm.id, bm.book_id, b.title as book_title, bm.book_file_id, bm.label, bm.note,
                   bm.location_type, bm.location_value, bm.page_number, bm.chapter_title, bm.chapter_index, bm.created_at
              from bookmarks bm join books b on b.id = bm.book_id
             where b.created_by = ? and b.deleted_at is null
             order by bm.created_at desc limit 15
            """, userId);

        var recentHighlights = db.queryForList("""
            select h.id, h.book_id, b.title as book_title, h.book_file_id, h.selected_text, h.color,
                   h.location_type, h.start_location, h.end_location, h.page_number, h.chapter_title,
                   h.chapter_index, h.custom_label, h.is_favorite_quote, h.annotation_note, h.created_at
              from book_highlights h join books b on b.id = h.book_id
             where b.created_by = ? and b.deleted_at is null
             order by h.created_at desc limit 15
            """, userId);

        var recentNotes = db.queryForList("""
            select n.id, n.book_id, b.title as book_title, n.title, n.content, n.note_category,
                   n.chapter_title, n.is_ai_generated, n.updated_at
              from book_notes n join books b on b.id = n.book_id
             where b.created_by = ? and b.deleted_at is null
             order by n.updated_at desc limit 15
            """, userId);

        var recentPositions = db.queryForList("""
            select p.book_id, p.book_file_id, p.location_type, p.location_value, p.page_number, p.total_pages,
                   p.progress_percentage, p.chapter_title, p.chapter_index, p.updated_at
              from book_reading_positions p join books b on b.id = p.book_id
             where b.created_by = ? and b.deleted_at is null
             order by p.updated_at desc
            """, userId);

        return Map.of(
                "bookCounts", bookCounts,
                "recentBookmarks", recentBookmarks,
                "recentHighlights", recentHighlights,
                "recentNotes", recentNotes,
                "readingPositions", recentPositions
        );
    }

    @GetMapping("/books/{bookId}")
    @Transactional(readOnly = true)
    public Map<String, Object> bookJournal(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);

        var bookmarks = db.queryForList("""
            select id, book_id, book_file_id, label, note, location_type, location_value,
                   page_number, chapter_title, chapter_index, reading_cycle_id, reading_session_id,
                   created_at, updated_at
              from bookmarks where book_id = ? order by created_at desc
            """, bookId);

        var highlights = db.queryForList("""
            select id, book_id, book_file_id, selected_text, location_type, start_location, end_location,
                   page_number, color, annotation_note, chapter_title, chapter_index, custom_label,
                   is_favorite_quote, reading_cycle_id, created_at, updated_at
              from book_highlights where book_id = ? order by created_at desc
            """, bookId);

        var annotations = db.queryForList("""
            select id, book_id, book_file_id, type, selected_text, note_text, color, page_number,
                   location_data::text as location_data, chapter_title, chapter_index, tags_json,
                   reading_cycle_id, created_at, updated_at
              from annotations where book_id = ? and user_id = ? order by created_at desc
            """, bookId, userId);

        var voiceNotes = db.queryForList("""
            select id, book_id, book_file_id, reading_cycle_id, title, chapter_title, location_type,
                   location_value, page_number, duration_ms, mime_type, byte_size, transcript,
                   transcript_status, created_at, updated_at
              from voice_notes where book_id = ? and user_id = ? order by created_at desc
            """, bookId, userId);

        var notes = db.queryForList("""
            select id, book_id, title, content, note_category, chapter_title, chapter_index,
                   tags_json, is_ai_generated, reading_cycle_id, created_at, updated_at
              from book_notes where book_id = ? order by updated_at desc
            """, bookId);

        var reviews = db.queryForList("""
            select id, book_id, reading_cycle_id, source_scope, title_heading, rating_stars,
                   recommendation_verdict, document_json::text as document_json,
                   design_json::text as design_json, source_entry_ids::text as source_entry_ids,
                   ai_provenance::text as ai_provenance, generation_status,
                   privacy_settings::text as privacy_settings, version, created_at, updated_at
              from illustrated_reviews where book_id = ? and user_id = ? and is_deleted = false
             order by updated_at desc
            """, bookId, userId);

        var cycles = db.queryForList("""
            select id, started_at, completed_at, stopped_at, previous_status, page_number,
                   total_pages, stars, review, reason, archived_at
              from library_reading_cycle where book_id = ? order by archived_at desc
            """, bookId);

        var positions = db.queryForList("""
            select id, book_id, book_file_id, location_type, location_value, page_number, total_pages,
                   progress_percentage, chapter_title, chapter_index, snippet, updated_at
              from book_reading_positions where book_id = ? order by updated_at desc
            """, bookId);

        return Map.of(
                "bookId", bookId,
                "bookmarks", bookmarks,
                "highlights", highlights,
                "annotations", annotations,
                "voiceNotes", voiceNotes,
                "notes", notes,
                "illustratedReviews", reviews,
                "cycles", cycles,
                "positions", positions
        );
    }

    public record BookmarkInput(
            UUID bookFileId,
            String label,
            String note,
            String locationType,
            String locationValue,
            Integer pageNumber,
            String chapterTitle,
            Integer chapterIndex,
            UUID readingCycleId,
            UUID readingSessionId,
            UUID clientId
    ) {}

    @PostMapping("/books/{bookId}/bookmarks")
    @Transactional
    public ResponseEntity<Map<String, Object>> createBookmark(
            @AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId, @RequestBody BookmarkInput in) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);
        if (in.clientId() != null) {
            var existing = db.queryForList(
                    "select * from bookmarks where book_id=? and client_id=?", bookId, in.clientId());
            if (!existing.isEmpty()) return ResponseEntity.ok(existing.getFirst());
        }
        String locType = in.locationType() != null ? in.locationType().toUpperCase(Locale.ROOT) : "PHYSICAL_PAGE";
        if (!Set.of("PDF_PAGE", "EPUB_CFI", "DOCX_ANCHOR", "PHYSICAL_PAGE", "TXT_OFFSET").contains(locType)) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid locationType");
        }
        String locVal = in.locationValue() != null && !in.locationValue().isBlank()
                ? in.locationValue()
                : "page=" + (in.pageNumber() != null ? in.pageNumber() : 1);
        UUID id = UUID.randomUUID();
        db.update("""
            insert into bookmarks(id, book_id, book_file_id, label, note, location_type, location_value,
                                  page_number, chapter_title, chapter_index, reading_cycle_id, reading_session_id, client_id)
            values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, id, bookId, in.bookFileId(), trimMax(in.label(), 150), in.note(), locType, locVal,
                positiveOrNull(in.pageNumber()), trimMax(in.chapterTitle(), 300), in.chapterIndex(),
                in.readingCycleId(), in.readingSessionId(), in.clientId());
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(db.queryForMap("select * from bookmarks where id=?", id));
    }

    public record HighlightInput(
            UUID bookFileId,
            String selectedText,
            String locationType,
            String startLocation,
            String endLocation,
            Integer pageNumber,
            String color,
            String annotationNote,
            String chapterTitle,
            Integer chapterIndex,
            String customLabel,
            Boolean isFavoriteQuote,
            UUID readingCycleId,
            UUID clientId
    ) {}

    @PostMapping("/books/{bookId}/highlights")
    @Transactional
    public ResponseEntity<Map<String, Object>> createHighlight(
            @AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId, @RequestBody HighlightInput in) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);
        if (in.selectedText() == null || in.selectedText().isBlank()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "selectedText is required");
        }
        if (in.clientId() != null) {
            var existing = db.queryForList(
                    "select * from book_highlights where book_id=? and client_id=?", bookId, in.clientId());
            if (!existing.isEmpty()) return ResponseEntity.ok(existing.getFirst());
        }
        String locType = in.locationType() != null ? in.locationType().toUpperCase(Locale.ROOT) : "PHYSICAL_PAGE";
        String color = in.color() != null ? in.color().toUpperCase(Locale.ROOT) : "YELLOW";
        if (!Set.of("YELLOW", "GREEN", "BLUE", "PINK", "PURPLE", "ORANGE", "ROSE", "SAGE", "LAVENDER", "PEACH").contains(color)) {
            color = "YELLOW";
        }
        String startLoc = in.startLocation() != null && !in.startLocation().isBlank() ? in.startLocation() : "offset=0";
        String endLoc = in.endLocation() != null && !in.endLocation().isBlank() ? in.endLocation() : startLoc;
        UUID id = UUID.randomUUID();
        db.update("""
            insert into book_highlights(id, book_id, book_file_id, selected_text, location_type, start_location,
                                        end_location, page_number, color, annotation_note, chapter_title,
                                        chapter_index, custom_label, is_favorite_quote, reading_cycle_id, client_id)
            values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, id, bookId, in.bookFileId(), in.selectedText().trim(), locType, startLoc, endLoc,
                positiveOrNull(in.pageNumber()), color, in.annotationNote(), trimMax(in.chapterTitle(), 300),
                in.chapterIndex(), trimMax(in.customLabel(), 120), Boolean.TRUE.equals(in.isFavoriteQuote()),
                in.readingCycleId(), in.clientId());
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(db.queryForMap("select * from book_highlights where id=?", id));
    }

    public record HighlightPatch(
            String color,
            String annotationNote,
            String customLabel,
            Boolean isFavoriteQuote,
            String startLocation,
            String endLocation,
            String selectedText
    ) {}

    @PatchMapping("/books/{bookId}/highlights/{highlightId}")
    @Transactional
    public Map<String, Object> updateHighlight(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID highlightId,
            @RequestBody HighlightPatch in) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);
        var rows = db.queryForList("select * from book_highlights where id=? and book_id=?", highlightId, bookId);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Highlight not found");
        String color = in.color() != null ? in.color().toUpperCase(Locale.ROOT) : null;
        db.update("""
            update book_highlights
               set color = coalesce(?, color),
                   annotation_note = coalesce(?, annotation_note),
                   custom_label = coalesce(?, custom_label),
                   is_favorite_quote = coalesce(?, is_favorite_quote),
                   start_location = coalesce(?, start_location),
                   end_location = coalesce(?, end_location),
                   selected_text = coalesce(?, selected_text),
                   updated_at = now()
             where id=? and book_id=?
            """, color, in.annotationNote(), trimMax(in.customLabel(), 120), in.isFavoriteQuote(),
                in.startLocation(), in.endLocation(), in.selectedText(), highlightId, bookId);
        return db.queryForMap("select * from book_highlights where id=?", highlightId);
    }

    public record AnnotationInput(
            UUID bookFileId,
            String type,
            String selectedText,
            String noteText,
            String color,
            Integer pageNumber,
            String locationData,
            String chapterTitle,
            Integer chapterIndex,
            List<String> tags,
            UUID readingCycleId,
            UUID clientId
    ) {}

    @PostMapping("/books/{bookId}/annotations")
    @Transactional
    public ResponseEntity<Map<String, Object>> createAnnotation(
            @AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId, @RequestBody AnnotationInput in) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);
        if (in.clientId() != null) {
            var existing = db.queryForList(
                    "select id, book_id, book_file_id, type, selected_text, note_text, color, page_number, location_data::text as location_data, chapter_title, chapter_index, tags_json, reading_cycle_id, created_at, updated_at from annotations where user_id=? and client_id=?",
                    userId, in.clientId());
            if (!existing.isEmpty()) return ResponseEntity.ok(existing.getFirst());
        }
        String type = in.type() != null ? in.type().toUpperCase(Locale.ROOT) : "NOTE";
        if (!Set.of("HIGHLIGHT", "NOTE", "QUOTE").contains(type)) type = "NOTE";
        String locJson = (in.locationData() != null && !in.locationData().isBlank()) ? in.locationData() : "{}";
        String tagsJson = writeJsonSafe(in.tags() != null ? in.tags() : List.of(), "[]");
        UUID id = UUID.randomUUID();
        db.update("""
            insert into annotations(id, user_id, book_id, book_file_id, type, selected_text, note_text, color,
                                    page_number, location_data, chapter_title, chapter_index, tags_json, reading_cycle_id, client_id)
            values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?::jsonb, ?, ?, ?, ?, ?)
            """, id, userId, bookId, in.bookFileId(), type, in.selectedText(), in.noteText(), in.color(),
                positiveOrNull(in.pageNumber()), locJson, trimMax(in.chapterTitle(), 300),
                in.chapterIndex(), tagsJson, in.readingCycleId(), in.clientId());
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(db.queryForMap(
                        "select id, book_id, book_file_id, type, selected_text, note_text, color, page_number, location_data::text as location_data, chapter_title, chapter_index, tags_json, reading_cycle_id, created_at, updated_at from annotations where id=?",
                        id));
    }

    public record AnnotationPatch(String noteText, String color, List<String> tags) {}

    @PatchMapping("/books/{bookId}/annotations/{annotationId}")
    @Transactional
    public Map<String, Object> updateAnnotation(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID annotationId,
            @RequestBody AnnotationPatch in) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);
        String tagsJson = in.tags() != null ? writeJsonSafe(in.tags(), "[]") : null;
        int n = db.update("""
            update annotations
               set note_text = coalesce(?, note_text),
                   color = coalesce(?, color),
                   tags_json = coalesce(?, tags_json),
                   updated_at = now()
             where id=? and book_id=? and user_id=?
            """, in.noteText(), in.color(), tagsJson, annotationId, bookId, userId);
        if (n == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Annotation not found");
        return db.queryForMap(
                "select id, book_id, book_file_id, type, selected_text, note_text, color, page_number, location_data::text as location_data, chapter_title, chapter_index, tags_json, reading_cycle_id, created_at, updated_at from annotations where id=?",
                annotationId);
    }

    public record NoteInput(
            String title,
            String content,
            String noteCategory,
            String chapterTitle,
            Integer chapterIndex,
            List<String> tags,
            Boolean isAiGenerated,
            UUID readingCycleId,
            UUID clientId
    ) {}

    @PostMapping("/books/{bookId}/notes")
    @Transactional
    public ResponseEntity<Map<String, Object>> createNote(
            @AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId, @RequestBody NoteInput in) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);
        if (in.content() == null || in.content().isBlank()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "content is required");
        }
        if (in.clientId() != null) {
            var existing = db.queryForList(
                    "select * from book_notes where book_id=? and client_id=?", bookId, in.clientId());
            if (!existing.isEmpty()) return ResponseEntity.ok(existing.getFirst());
        }
        String title = in.title() != null && !in.title().isBlank() ? in.title().trim() : "Reading Note";
        String cat = in.noteCategory() != null && !in.noteCategory().isBlank() ? in.noteCategory().toUpperCase(Locale.ROOT) : "REFLECTION";
        String tagsJson = writeJsonSafe(in.tags() != null ? in.tags() : List.of(), "[]");
        UUID id = UUID.randomUUID();
        db.update("""
            insert into book_notes(id, book_id, title, content, note_category, chapter_title, chapter_index,
                                   tags_json, is_ai_generated, reading_cycle_id, client_id)
            values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, id, bookId, trimMax(title, 200), in.content().trim(), trimMax(cat, 50),
                trimMax(in.chapterTitle(), 300), in.chapterIndex(), tagsJson,
                Boolean.TRUE.equals(in.isAiGenerated()), in.readingCycleId(), in.clientId());
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(db.queryForMap("select * from book_notes where id=?", id));
    }

    @PatchMapping("/books/{bookId}/notes/{noteId}")
    @Transactional
    public Map<String, Object> updateNote(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID noteId,
            @RequestBody NoteInput in) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);
        String tagsJson = in.tags() != null ? writeJsonSafe(in.tags(), "[]") : null;
        int n = db.update("""
            update book_notes
               set title = coalesce(?, title),
                   content = coalesce(?, content),
                   note_category = coalesce(?, note_category),
                   chapter_title = coalesce(?, chapter_title),
                   chapter_index = coalesce(?, chapter_index),
                   tags_json = coalesce(?, tags_json),
                   updated_at = now()
             where id=? and book_id=?
            """, trimMax(in.title(), 200), in.content(), trimMax(in.noteCategory(), 50),
                trimMax(in.chapterTitle(), 300), in.chapterIndex(), tagsJson, noteId, bookId);
        if (n == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Note not found");
        return db.queryForMap("select * from book_notes where id=?", noteId);
    }

    private String writeJsonSafe(Object value, String fallback) {
        try {
            return json.writeValueAsString(value);
        } catch (Exception e) {
            return fallback;
        }
    }

    private static String trimMax(String v, int max) {
        if (v == null) return null;
        String t = v.trim();
        if (t.isEmpty()) return null;
        return t.length() > max ? t.substring(0, max) : t;
    }

    private static Integer positiveOrNull(Integer n) {
        return n != null && n > 0 ? n : null;
    }
}
