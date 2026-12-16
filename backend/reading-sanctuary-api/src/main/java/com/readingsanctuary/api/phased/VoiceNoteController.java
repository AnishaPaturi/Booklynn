package com.readingsanctuary.api.phased;

import java.io.IOException;
import java.util.*;

import org.springframework.core.io.Resource;
import org.springframework.http.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.bookfile.service.LocalFileStorageService;

@RestController
@RequestMapping("/api/v1/books/{bookId}/voice-notes")
public class VoiceNoteController {

    private final JdbcTemplate db;
    private final LocalFileStorageService storage;

    public VoiceNoteController(JdbcTemplate db, LocalFileStorageService storage) {
        this.db = db;
        this.storage = storage;
    }

    private UUID owner(Jwt jwt, UUID bookId) {
        UUID userId = UUID.fromString(jwt.getSubject());
        Boolean ok = db.queryForObject(
                "select exists(select 1 from books where id=? and created_by=? and deleted_at is null)",
                Boolean.class, bookId, userId);
        if (!Boolean.TRUE.equals(ok)) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Book not found");
        }
        return userId;
    }

    @GetMapping
    public List<Map<String, Object>> list(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId) {
        UUID userId = owner(jwt, bookId);
        return db.queryForList("""
            select id, book_id, book_file_id, reading_cycle_id, title, chapter_title,
                   location_type, location_value, page_number, duration_ms, mime_type,
                   byte_size, transcript, transcript_status, created_at, updated_at
              from voice_notes where book_id=? and user_id=? order by created_at desc
            """, bookId, userId);
    }

    @PostMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @Transactional
    public ResponseEntity<Map<String, Object>> upload(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @RequestParam("file") MultipartFile file,
            @RequestParam(value = "title", required = false) String title,
            @RequestParam(value = "chapterTitle", required = false) String chapterTitle,
            @RequestParam(value = "bookFileId", required = false) UUID bookFileId,
            @RequestParam(value = "locationType", required = false) String locationType,
            @RequestParam(value = "locationValue", required = false) String locationValue,
            @RequestParam(value = "pageNumber", required = false) Integer pageNumber,
            @RequestParam(value = "durationMs", defaultValue = "0") long durationMs,
            @RequestParam(value = "clientId", required = false) UUID clientId) throws IOException {
        UUID userId = owner(jwt, bookId);
        if (clientId != null) {
            var existing = db.queryForList(
                    "select id, book_id, book_file_id, reading_cycle_id, title, chapter_title, location_type, location_value, page_number, duration_ms, mime_type, byte_size, transcript, transcript_status, created_at, updated_at from voice_notes where user_id=? and client_id=?",
                    userId, clientId);
            if (!existing.isEmpty()) return ResponseEntity.ok(existing.getFirst());
        }
        if (file == null || file.isEmpty() || file.getSize() > 50 * 1024 * 1024L) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Provide an audio recording up to 50 MB.");
        }
        String name = Objects.requireNonNullElse(file.getOriginalFilename(), "voice-note.webm");
        int dot = name.lastIndexOf('.');
        String ext = dot > 0 ? name.substring(dot + 1).toLowerCase(Locale.ROOT) : "webm";
        if (!Set.of("webm", "m4a", "mp3", "wav", "ogg", "aac", "mp4").contains(ext)) {
            ext = "webm";
        }
        String storageKey = storage.store(file, ext);
        UUID id = UUID.randomUUID();
        String finalTitle = (title != null && !title.isBlank()) ? title.trim() : "Voice Note";
        if (finalTitle.length() > 200) finalTitle = finalTitle.substring(0, 200);
        String mime = Objects.requireNonNullElse(file.getContentType(), "audio/" + ext);
        db.update("""
            insert into voice_notes(id, user_id, book_id, book_file_id, title, chapter_title,
                                    location_type, location_value, page_number, duration_ms,
                                    mime_type, byte_size, storage_key, client_id)
            values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, id, userId, bookId, bookFileId, finalTitle,
                chapterTitle != null && !chapterTitle.isBlank() ? chapterTitle.trim() : null,
                locationType, locationValue, pageNumber != null && pageNumber > 0 ? pageNumber : null,
                Math.max(0, durationMs), mime, file.getSize(), storageKey, clientId);
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(db.queryForMap(
                        "select id, book_id, book_file_id, reading_cycle_id, title, chapter_title, location_type, location_value, page_number, duration_ms, mime_type, byte_size, transcript, transcript_status, created_at, updated_at from voice_notes where id=?",
                        id));
    }

    @GetMapping("/{voiceNoteId}/audio")
    public ResponseEntity<Resource> streamAudio(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID voiceNoteId) throws IOException {
        UUID userId = owner(jwt, bookId);
        var rows = db.queryForList(
                "select storage_key, mime_type from voice_notes where id=? and book_id=? and user_id=?",
                voiceNoteId, bookId, userId);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Voice note not found");
        String storageKey = (String) rows.getFirst().get("storage_key");
        String mime = (String) rows.getFirst().get("mime_type");
        Resource res = storage.load(storageKey);
        return ResponseEntity.ok()
                .contentType(MediaType.parseMediaType(mime != null ? mime : "audio/webm"))
                .contentLength(res.contentLength())
                .body(res);
    }

    public record UpdateVoiceNote(String title, String transcript) {}

    @PatchMapping("/{voiceNoteId}")
    @Transactional
    public Map<String, Object> update(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID voiceNoteId,
            @RequestBody UpdateVoiceNote body) {
        UUID userId = owner(jwt, bookId);
        int n = db.update("""
            update voice_notes
               set title = coalesce(?, title),
                   transcript = coalesce(?, transcript),
                   transcript_status = case when cast(? as text) is not null then 'MANUAL' else transcript_status end,
                   updated_at = now()
             where id=? and book_id=? and user_id=?
            """, body.title() != null && !body.title().isBlank() ? body.title().trim() : null,
                body.transcript(), body.transcript(), voiceNoteId, bookId, userId);
        if (n == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Voice note not found");
        return db.queryForMap(
                "select id, book_id, book_file_id, reading_cycle_id, title, chapter_title, location_type, location_value, page_number, duration_ms, mime_type, byte_size, transcript, transcript_status, created_at, updated_at from voice_notes where id=?",
                voiceNoteId);
    }

    @PostMapping("/{voiceNoteId}/transcribe")
    public Map<String, Object> transcribe(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID voiceNoteId) {
        UUID userId = owner(jwt, bookId);
        var rows = db.queryForList("select id from voice_notes where id=? and book_id=? and user_id=?", voiceNoteId, bookId, userId);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Voice note not found");
        String sttUrl = System.getenv("STT_API_URL");
        if (sttUrl == null || sttUrl.isBlank()) {
            return Map.of(
                    "status", "PROVIDER_UNAVAILABLE",
                    "message", "Automatic voice transcription requires a configured backend STT provider. You can still play back or add manual notes."
            );
        }
        return Map.of("status", "PROVIDER_UNAVAILABLE", "message", "Transcription provider not yet configured.");
    }

    @DeleteMapping("/{voiceNoteId}")
    @Transactional
    public ResponseEntity<Void> delete(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID voiceNoteId) throws IOException {
        UUID userId = owner(jwt, bookId);
        var rows = db.queryForList(
                "select storage_key from voice_notes where id=? and book_id=? and user_id=?",
                voiceNoteId, bookId, userId);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Voice note not found");
        String storageKey = (String) rows.getFirst().get("storage_key");
        db.update("delete from voice_notes where id=? and user_id=?", voiceNoteId, userId);
        try { storage.delete(storageKey); } catch (IOException ignored) {}
        return ResponseEntity.noContent().build();
    }
}
