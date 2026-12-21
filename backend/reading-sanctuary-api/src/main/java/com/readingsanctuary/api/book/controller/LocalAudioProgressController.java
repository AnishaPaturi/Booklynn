package com.readingsanctuary.api.book.controller;

import java.time.OffsetDateTime;
import java.util.UUID;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/v1/books/{bookId}/local-audio-progress")
public class LocalAudioProgressController {
    private final JdbcTemplate db;
    public LocalAudioProgressController(JdbcTemplate db) { this.db = db; }

    public record Progress(
        @NotNull @Pattern(regexp="[a-f0-9]{64}") String trackSha256,
        @PositiveOrZero long positionMs,
        @DecimalMin("0.25") @DecimalMax("4.0") double playbackSpeed,
        boolean completed,
        @NotNull OffsetDateTime listenedAt) {}

    private void requireOwner(UUID owner, UUID book) {
        if (db.queryForList("select id from books where id=? and created_by=? and deleted_at is null",
                book, owner).isEmpty()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        }
    }

    @GetMapping
    public Progress get(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId) {
        UUID owner = UUID.fromString(jwt.getSubject());
        requireOwner(owner, bookId);
        var rows = db.query("""
            select track_sha256, position_ms, playback_speed, completed, listened_at
            from local_audio_progress where user_id=? and book_id=?
            """, (rs, n) -> new Progress(rs.getString(1), rs.getLong(2),
            rs.getDouble(3), rs.getBoolean(4), rs.getObject(5, OffsetDateTime.class)),
            owner, bookId);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        return rows.get(0);
    }

    @PutMapping
    @Transactional
    public Progress put(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId,
                        @Valid @RequestBody Progress p) {
        UUID owner = UUID.fromString(jwt.getSubject());
        requireOwner(owner, bookId);
        if (p.listenedAt().isAfter(OffsetDateTime.now().plusMinutes(5))) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid future timestamp");
        }
        if (db.queryForList("select sha256 from local_file_fingerprints where user_id=? and book_id=? and sha256=?",
                owner, bookId, p.trackSha256()).isEmpty()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Track not registered for book");
        }
        db.update("""
            insert into local_audio_progress(user_id,book_id,track_sha256,position_ms,playback_speed,completed,listened_at)
            values (?,?,?,?,?,?,?)
            on conflict(user_id,book_id) do update set
              track_sha256=excluded.track_sha256, position_ms=excluded.position_ms,
              playback_speed=excluded.playback_speed, completed=excluded.completed,
              listened_at=excluded.listened_at
            where excluded.listened_at > local_audio_progress.listened_at
            """, owner, bookId, p.trackSha256(), p.positionMs(), p.playbackSpeed(),
            p.completed(), p.listenedAt());
        return get(jwt, bookId);
    }

    public record Entry(@NotNull UUID id, @NotNull @Pattern(regexp="bookmark|session") String kind,
        @NotNull OffsetDateTime changedAt, boolean deleted,
        @Pattern(regexp="[a-f0-9]{64}") String trackSha256, @PositiveOrZero Long positionMs,
        @Size(max=256) String title, @Size(max=4096) String note,
        @Pattern(regexp="[a-zA-Z0-9_-]{1,32}") String category, boolean favorite,
        @NotNull OffsetDateTime createdAt, OffsetDateTime endedAt,
        @PositiveOrZero Long listenedMs) {}
    public record Batch(@NotEmpty @Size(max=50) java.util.List<@Valid @NotNull Entry> entries) {}

    @PutMapping("/journal")
    @Transactional
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void saveEntries(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId,
                            @Valid @RequestBody Batch batch) {
        UUID owner = UUID.fromString(jwt.getSubject());
        requireOwner(owner, bookId);
        for (Entry e : batch.entries()) {
            boolean bookmark = "bookmark".equals(e.kind());
            if (e.changedAt().isAfter(OffsetDateTime.now().plusMinutes(5))
                    || (!bookmark && (e.listenedMs() == null || e.trackSha256() != null || e.deleted()))
                    || (bookmark && !e.deleted() && (e.positionMs() == null || e.trackSha256() == null))
                    || (e.endedAt() != null && e.endedAt().isBefore(e.createdAt()))) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
            }
            for (String text : new String[]{e.title(), e.note()}) {
                if (text != null && (text.toLowerCase(java.util.Locale.ROOT).contains(";base64,")
                        || text.matches("(?s).*[A-Za-z0-9+/]{192,}={0,2}.*"))) {
                    throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
                }
            }
            if (e.trackSha256() != null && db.queryForList(
                    "select sha256 from local_file_fingerprints where user_id=? and book_id=? and sha256=?",
                    owner, bookId, e.trackSha256()).isEmpty()) {
                throw new ResponseStatusException(HttpStatus.NOT_FOUND);
            }
            db.update("""
                insert into local_audio_journal(user_id,book_id,entry_id,kind,changed_at,deleted,
                    track_sha256,position_ms,title,note,category,favorite,created_at,ended_at,listened_ms)
                values (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
                on conflict(user_id,book_id,entry_id) do update set
                    changed_at=excluded.changed_at, deleted=excluded.deleted, track_sha256=excluded.track_sha256,
                    position_ms=excluded.position_ms, title=excluded.title, note=excluded.note,
                    category=excluded.category, favorite=excluded.favorite, ended_at=excluded.ended_at,
                    listened_ms=excluded.listened_ms
                where local_audio_journal.kind=excluded.kind and not local_audio_journal.deleted
                    and (excluded.deleted or excluded.changed_at > local_audio_journal.changed_at)
                    and (excluded.kind='bookmark' or excluded.listened_ms >= local_audio_journal.listened_ms)
                """, owner, bookId, e.id(), e.kind(), e.changedAt(), e.deleted(), e.trackSha256(),
                e.positionMs(), e.title(), e.note(), e.category(), e.favorite(), e.createdAt(),
                e.endedAt(), e.listenedMs());
        }
    }

    @GetMapping("/journal")
    public java.util.List<Entry> entries(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId,
                                          @RequestParam(required=false) UUID after) {
        UUID owner = UUID.fromString(jwt.getSubject());
        requireOwner(owner, bookId);
        return db.query("""
            select entry_id,kind,changed_at,deleted,track_sha256,position_ms,title,note,category,
                favorite,created_at,ended_at,listened_ms from local_audio_journal
            where user_id=? and book_id=? and (cast(? as uuid) is null or entry_id > ?)
            order by entry_id limit 100
            """, (rs, n) -> new Entry(rs.getObject(1,UUID.class),rs.getString(2),
                rs.getObject(3,OffsetDateTime.class),rs.getBoolean(4),rs.getString(5),rs.getObject(6,Long.class),
                rs.getString(7),rs.getString(8),rs.getString(9),rs.getBoolean(10),
                rs.getObject(11,OffsetDateTime.class),rs.getObject(12,OffsetDateTime.class),
                rs.getObject(13,Long.class)),owner,bookId,after,after);
    }
}
