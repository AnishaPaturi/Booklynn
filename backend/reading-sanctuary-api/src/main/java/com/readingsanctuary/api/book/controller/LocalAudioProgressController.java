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
}
