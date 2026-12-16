package com.readingsanctuary.api.phased;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.util.*;

import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import tools.jackson.databind.ObjectMapper;

@RestController
@RequestMapping("/api/v1/reading-sessions")
public class PhaseDReadingSessionController {

    private final JdbcTemplate db;
    private final ObjectMapper json;

    public PhaseDReadingSessionController(JdbcTemplate db, ObjectMapper json) {
        this.db = db;
        this.json = json;
    }

    private UUID owner(Jwt jwt) {
        return UUID.fromString(jwt.getSubject());
    }

    private void requireBookOwned(UUID userId, UUID bookId) {
        Boolean ok = db.queryForObject(
                "select exists(select 1 from books where id=? and created_by=? and deleted_at is null)",
                Boolean.class, bookId, userId);
        if (!Boolean.TRUE.equals(ok)) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Book not found");
    }

    @GetMapping
    @Transactional(readOnly = true)
    public List<Map<String, Object>> listAll(@AuthenticationPrincipal Jwt jwt) {
        UUID userId = owner(jwt);
        return db.queryForList("""
            select s.*, b.title as book_title, b.total_pages as book_total_pages
              from reading_sessions_detail s
              join books b on b.id = s.book_id
             where s.user_id = ?
             order by s.started_at desc
             limit 150
            """, userId);
    }

    @GetMapping("/books/{bookId}")
    @Transactional(readOnly = true)
    public List<Map<String, Object>> listByBook(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);
        return db.queryForList("""
            select * from reading_sessions_detail
             where user_id = ? and book_id = ?
             order by started_at desc
             limit 100
            """, userId, bookId);
    }

    @GetMapping("/stats")
    @Transactional(readOnly = true)
    public Map<String, Object> stats(@AuthenticationPrincipal Jwt jwt) {
        UUID userId = owner(jwt);
        var totals = db.queryForMap("""
            select coalesce(sum(active_seconds), 0) as total_active_seconds,
                   coalesce(sum(pages_read), 0) as total_pages_read,
                   coalesce(sum(chapters_completed), 0) as total_chapters_completed,
                   count(*) filter (where session_status = 'COMPLETED' or session_status = 'CORRECTED') as completed_sessions
              from reading_sessions_detail
             where user_id = ?
            """, userId);

        var perBookSpeed = db.queryForList("""
            select book_id,
                   sum(active_seconds) as active_seconds,
                   sum(pages_read) as pages_read,
                   sum(greatest(0, end_progress - start_progress)) as progress_delta,
                   count(*) as session_count
              from reading_sessions_detail
             where user_id = ? and active_seconds >= 30 and (pages_read > 0 or end_progress > start_progress)
             group by book_id
            """, userId);

        long sec = ((Number) totals.get("total_active_seconds")).longValue();
        long pages = ((Number) totals.get("total_pages_read")).longValue();
        Double avgPagesPerHour = sec >= 120 && pages >= 2
                ? Math.round((pages * 3600.0 / sec) * 10.0) / 10.0
                : null;

        return Map.of(
                "totalActiveSeconds", sec,
                "totalPagesRead", pages,
                "totalChaptersCompleted", totals.get("total_chapters_completed"),
                "completedSessions", totals.get("completed_sessions"),
                "averagePagesPerHour", avgPagesPerHour != null ? avgPagesPerHour : 0,
                "hasObservedSpeed", avgPagesPerHour != null,
                "perBook", perBookSpeed
        );
    }

    public record StartSession(
            UUID bookId,
            UUID bookFileId,
            UUID readingCycleId,
            String readingFormat,
            String startLocation,
            String startChapter,
            Double startProgress,
            String deviceInfo,
            UUID clientId
    ) {}

    @PostMapping("/start")
    @Transactional
    public Map<String, Object> start(@AuthenticationPrincipal Jwt jwt, @RequestBody StartSession body) {
        UUID userId = owner(jwt);
        if (body.bookId() == null) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "bookId is required");
        requireBookOwned(userId, body.bookId());
        if (body.clientId() != null) {
            var existing = db.queryForList(
                    "select * from reading_sessions_detail where user_id=? and client_id=?", userId, body.clientId());
            if (!existing.isEmpty()) return existing.getFirst();
        }
        // Pause/close any lingering active session for this user
        db.update("""
            update reading_sessions_detail
               set session_status = 'COMPLETED', ended_at = coalesce(ended_at, now()), updated_at = now()
             where user_id = ? and session_status = 'ACTIVE'
            """, userId);

        String fmt = body.readingFormat() != null ? body.readingFormat().toUpperCase(Locale.ROOT) : "EPUB";
        if (!Set.of("EPUB", "PDF", "TXT", "PHYSICAL").contains(fmt)) fmt = "EPUB";
        double startPct = body.startProgress() != null ? Math.max(0, Math.min(100, body.startProgress())) : 0;
        UUID id = UUID.randomUUID();
        db.update("""
            insert into reading_sessions_detail(
                id, user_id, book_id, book_file_id, reading_cycle_id, reading_format,
                start_location, end_location, start_chapter, end_chapter,
                start_progress, end_progress, device_info, session_status, is_manual, client_id
            ) values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'ACTIVE', false, ?)
            """, id, userId, body.bookId(), body.bookFileId(), body.readingCycleId(), fmt,
                body.startLocation(), body.startLocation(), body.startChapter(), body.startChapter(),
                BigDecimal.valueOf(startPct), BigDecimal.valueOf(startPct),
                body.deviceInfo(), body.clientId());

        // Ensure started_at is populated on book if unread
        db.update("""
            update books
               set started_at = coalesce(started_at, current_date),
                   reading_status = case when reading_status = 'TO_READ' then 'CURRENTLY_READING'::reading_status else reading_status end,
                   last_read_at = now(),
                   updated_at = now()
             where id = ? and created_by = ?
            """, body.bookId(), userId);

        return db.queryForMap("select * from reading_sessions_detail where id=?", id);
    }

    public record HeartbeatSession(
            Integer addActiveSeconds,
            Integer addPausedSeconds,
            String endLocation,
            String endChapter,
            Double endProgress,
            Integer addPagesRead,
            Integer addChaptersCompleted,
            String status,
            List<Map<String, Object>> pausePeriods
    ) {}

    @PostMapping("/{sessionId}/heartbeat")
    @Transactional
    public Map<String, Object> heartbeat(
            @AuthenticationPrincipal Jwt jwt, @PathVariable UUID sessionId, @RequestBody HeartbeatSession body) {
        UUID userId = owner(jwt);
        var rows = db.queryForList("select * from reading_sessions_detail where id=? and user_id=?", sessionId, userId);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Reading session not found");
        int addActive = body.addActiveSeconds() != null ? Math.max(0, Math.min(300, body.addActiveSeconds())) : 0;
        int addPaused = body.addPausedSeconds() != null ? Math.max(0, Math.min(3600, body.addPausedSeconds())) : 0;
        int addPages = body.addPagesRead() != null ? Math.max(0, Math.min(500, body.addPagesRead())) : 0;
        int addChapters = body.addChaptersCompleted() != null ? Math.max(0, Math.min(100, body.addChaptersCompleted())) : 0;
        String nextStatus = body.status() != null && Set.of("ACTIVE", "PAUSED").contains(body.status().toUpperCase(Locale.ROOT))
                ? body.status().toUpperCase(Locale.ROOT)
                : null;
        String pausesJson = null;
        if (body.pausePeriods() != null) {
            try { pausesJson = json.writeValueAsString(body.pausePeriods()); } catch (Exception ignored) {}
        }
        BigDecimal endPct = body.endProgress() != null ? BigDecimal.valueOf(Math.max(0, Math.min(100, body.endProgress()))) : null;
        db.update("""
            update reading_sessions_detail
               set active_seconds = active_seconds + ?,
                   paused_seconds = paused_seconds + ?,
                   end_location = coalesce(?, end_location),
                   end_chapter = coalesce(?, end_chapter),
                   end_progress = coalesce(?, end_progress),
                   pages_read = pages_read + ?,
                   chapters_completed = chapters_completed + ?,
                   session_status = coalesce(?, session_status),
                   pause_periods_json = coalesce(?::jsonb, pause_periods_json),
                   last_active_at = now(),
                   updated_at = now()
             where id=? and user_id=?
            """, addActive, addPaused, body.endLocation(), body.endChapter(), endPct,
                addPages, addChapters, nextStatus, pausesJson, sessionId, userId);
        return db.queryForMap("select * from reading_sessions_detail where id=?", sessionId);
    }

    public record EndSession(
            Integer addActiveSeconds,
            String endLocation,
            String endChapter,
            Double endProgress,
            Integer pagesRead,
            Integer chaptersCompleted,
            String timezone,
            String note
    ) {}

    @PostMapping("/{sessionId}/end")
    @Transactional
    public Map<String, Object> end(
            @AuthenticationPrincipal Jwt jwt, @PathVariable UUID sessionId, @RequestBody(required = false) EndSession body) {
        UUID userId = owner(jwt);
        var rows = db.queryForList("select * from reading_sessions_detail where id=? and user_id=?", sessionId, userId);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Reading session not found");
        var current = rows.getFirst();
        if ("COMPLETED".equals(current.get("session_status"))) {
            return current;
        }
        int addActive = body != null && body.addActiveSeconds() != null ? Math.max(0, Math.min(300, body.addActiveSeconds())) : 0;
        BigDecimal endPct = body != null && body.endProgress() != null
                ? BigDecimal.valueOf(Math.max(0, Math.min(100, body.endProgress())))
                : null;
        Integer nextPagesRead = body != null && body.pagesRead() != null && body.pagesRead() >= 0
                ? body.pagesRead()
                : null;
        Integer nextChaptersCompleted = body != null && body.chaptersCompleted() != null && body.chaptersCompleted() >= 0
                ? body.chaptersCompleted()
                : null;
        db.update("""
            update reading_sessions_detail
               set active_seconds = active_seconds + ?,
                   end_location = coalesce(?, end_location),
                   end_chapter = coalesce(?, end_chapter),
                   end_progress = coalesce(?, end_progress),
                   pages_read = coalesce(?, pages_read),
                   chapters_completed = coalesce(?, chapters_completed),
                   note = coalesce(?, note),
                   session_status = 'COMPLETED',
                   ended_at = now(),
                   updated_at = now()
             where id=? and user_id=?
            """, addActive,
                body != null ? body.endLocation() : null,
                body != null ? body.endChapter() : null,
                endPct,
                nextPagesRead,
                nextChaptersCompleted,
                body != null ? body.note() : null,
                sessionId, userId);

        var updated = db.queryForMap("select * from reading_sessions_detail where id=?", sessionId);
        int totalSec = ((Number) updated.get("active_seconds")).intValue();
        if (totalSec > 0) {
            recordDailyActivitySegment(
                    userId,
                    sessionId,
                    (UUID) updated.get("book_id"),
                    toInstant(updated.get("started_at")),
                    toInstant(updated.get("ended_at")),
                    totalSec,
                    body != null ? body.timezone() : null
            );
        }
        return updated;
    }

    public record ManualProgressInput(
            UUID bookId,
            Integer currentPage,
            Integer totalPages,
            String currentChapter,
            Double progressPercentage,
            Integer durationMinutes,
            LocalDate readingDate,
            String note,
            boolean isCorrectionOnly,
            String timezone,
            UUID clientId
    ) {}

    @PostMapping("/manual")
    @Transactional
    public Map<String, Object> recordManual(@AuthenticationPrincipal Jwt jwt, @RequestBody ManualProgressInput body) {
        UUID userId = owner(jwt);
        if (body.bookId() == null) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "bookId is required");
        requireBookOwned(userId, body.bookId());

        var bookRow = db.queryForMap("select current_page, total_pages, reading_status::text as status from books where id=?", body.bookId());
        int prevPage = bookRow.get("current_page") != null ? ((Number) bookRow.get("current_page")).intValue() : 0;
        Integer existingTotal = bookRow.get("total_pages") != null ? ((Number) bookRow.get("total_pages")).intValue() : null;
        Integer nextTotal = body.totalPages() != null && body.totalPages() > 0 ? body.totalPages() : existingTotal;
        int nextPage = body.currentPage() != null ? Math.max(0, body.currentPage()) : prevPage;
        if (nextTotal != null && nextPage > nextTotal) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Current page cannot exceed total pages.");
        }

        double prevPct = nextTotal != null && nextTotal > 0 ? Math.min(100.0, (prevPage * 100.0) / nextTotal) : 0.0;
        double nextPct = body.progressPercentage() != null
                ? Math.max(0, Math.min(100, body.progressPercentage()))
                : (nextTotal != null && nextTotal > 0 ? Math.min(100.0, (nextPage * 100.0) / nextTotal) : prevPct);

        db.update("""
            update books
               set current_page = ?,
                   total_pages = coalesce(?, total_pages),
                   started_at = coalesce(started_at, current_date),
                   reading_status = case when reading_status = 'TO_READ' then 'CURRENTLY_READING'::reading_status else reading_status end,
                   last_read_at = now(),
                   updated_at = now()
             where id=? and created_by=?
            """, nextPage, nextTotal, body.bookId(), userId);

        if (body.currentChapter() != null && !body.currentChapter().isBlank()) {
            db.update("""
                insert into library_copy(book_id, revision, details)
                values (?, 1, jsonb_build_object('formats', 'Physical', 'chapter', ?))
                on conflict (book_id) do update
                   set details = jsonb_set(coalesce(library_copy.details, '{}'::jsonb), '{chapter}', to_jsonb(?::text), true),
                       revision = library_copy.revision + 1
                """, body.bookId(), body.currentChapter().trim(), body.currentChapter().trim());
        }

        if (body.isCorrectionOnly()) {
            return Map.of(
                    "mode", "CORRECTION_ONLY",
                    "bookId", body.bookId(),
                    "currentPage", nextPage,
                    "totalPages", nextTotal != null ? nextTotal : 0,
                    "progressPercentage", nextPct
            );
        }

        if (body.clientId() != null) {
            var existing = db.queryForList("select * from reading_sessions_detail where user_id=? and client_id=?", userId, body.clientId());
            if (!existing.isEmpty()) return existing.getFirst();
        }

        int sec = Math.max(0, (body.durationMinutes() != null ? body.durationMinutes() : 0) * 60);
        int pagesAdvanced = Math.max(0, nextPage - prevPage);
        LocalDate day = body.readingDate() != null ? body.readingDate() : LocalDate.now();
        ZoneId zone = safeZone(body.timezone());
        Instant started = day.atTime(12, 0).atZone(zone).toInstant();
        Instant ended = started.plusSeconds(Math.max(1, sec));
        UUID id = UUID.randomUUID();
        db.update("""
            insert into reading_sessions_detail(
                id, user_id, book_id, reading_format, started_at, ended_at, last_active_at,
                active_seconds, start_location, end_location, end_chapter,
                start_progress, end_progress, pages_read, session_status, is_manual, note, client_id
            ) values (?, ?, ?, 'PHYSICAL', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'COMPLETED', true, ?, ?)
            """, id, userId, body.bookId(),
                OffsetDateTime.ofInstant(started, zone),
                OffsetDateTime.ofInstant(ended, zone),
                OffsetDateTime.ofInstant(ended, zone),
                sec, "page=" + prevPage, "page=" + nextPage, body.currentChapter(),
                BigDecimal.valueOf(prevPct), BigDecimal.valueOf(nextPct), pagesAdvanced,
                body.note(), body.clientId());

        if (sec > 0) {
            recordDailyActivitySegment(userId, id, body.bookId(), started, ended, sec, body.timezone());
        }
        return db.queryForMap("select * from reading_sessions_detail where id=?", id);
    }

    public record CorrectSession(Integer activeSeconds, Integer pagesRead, Integer chaptersCompleted, String note) {}

    @PatchMapping("/{sessionId}")
    @Transactional
    public Map<String, Object> correct(
            @AuthenticationPrincipal Jwt jwt, @PathVariable UUID sessionId, @RequestBody CorrectSession body) {
        UUID userId = owner(jwt);
        int n = db.update("""
            update reading_sessions_detail
               set active_seconds = coalesce(?, active_seconds),
                   pages_read = coalesce(?, pages_read),
                   chapters_completed = coalesce(?, chapters_completed),
                   note = coalesce(?, note),
                   session_status = 'CORRECTED',
                   updated_at = now()
             where id=? and user_id=?
            """, body.activeSeconds() != null && body.activeSeconds() >= 0 ? body.activeSeconds() : null,
                body.pagesRead() != null && body.pagesRead() >= 0 ? body.pagesRead() : null,
                body.chaptersCompleted() != null && body.chaptersCompleted() >= 0 ? body.chaptersCompleted() : null,
                body.note(), sessionId, userId);
        if (n == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Reading session not found");
        return db.queryForMap("select * from reading_sessions_detail where id=?", sessionId);
    }

    private void recordDailyActivitySegment(
            UUID userId, UUID eventId, UUID bookId, Instant started, Instant ended, int seconds, String tz) {
        try {
            ZoneId zone = safeZone(tz);
            Instant safeStart = started != null ? started : Instant.now().minusSeconds(seconds);
            Instant safeEnd = (ended != null && ended.isAfter(safeStart)) ? ended : safeStart.plusSeconds(Math.max(1, seconds));
            int clampedSec = Math.max(1, Math.min(86400, seconds));
            LocalDate date = safeStart.atZone(zone).toLocalDate();
            db.update("""
                insert into activity_sessions(user_id, event_id, book_id, kind, started_at, ended_at, duration_seconds, activity_date)
                values (?, ?, ?, 'READING', ?, ?, ?, ?)
                on conflict (user_id, event_id) do update
                   set duration_seconds = excluded.duration_seconds,
                       ended_at = excluded.ended_at
                """, userId, eventId, bookId,
                    OffsetDateTime.ofInstant(safeStart, zone),
                    OffsetDateTime.ofInstant(safeEnd, zone),
                    clampedSec, date);
        } catch (Exception ignored) {}
    }

    private static ZoneId safeZone(String tz) {
        if (tz != null && !tz.isBlank()) {
            try { return ZoneId.of(tz); } catch (Exception ignored) {}
        }
        return ZoneId.systemDefault();
    }

    private static Instant toInstant(Object ts) {
        if (ts instanceof java.sql.Timestamp t) return t.toInstant();
        if (ts instanceof OffsetDateTime odt) return odt.toInstant();
        if (ts instanceof Instant i) return i;
        return Instant.now();
    }
}
