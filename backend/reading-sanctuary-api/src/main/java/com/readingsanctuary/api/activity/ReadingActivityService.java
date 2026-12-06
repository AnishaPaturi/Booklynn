package com.readingsanctuary.api.activity;

import static com.readingsanctuary.api.activity.ReadingActivityController.*;

import java.time.DateTimeException;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.List;
import java.util.UUID;
import java.util.stream.IntStream;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

@Service
class ReadingActivityService {
    private final JdbcClient jdbc;

    @Autowired(required = false)
    private com.readingsanctuary.api.notification.service.NotificationTriggerService notificationTriggerService;

    ReadingActivityService(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    @Transactional
    public SyncResult record(UUID user, ActivityBatch batch) {
        ZoneId zone;
        try {
            zone = ZoneId.of(batch.timezone());
        } catch (DateTimeException ex) {
            throw invalid("Invalid activity timezone");
        }

        Instant limit = Instant.now().plusSeconds(300);
        int pages = 0;
        int chapters = 0;
        int sessions = 0;
        for (PageEvent event : batch.pages()) pages += page(user, zone, limit, event);
        for (ChapterEvent event : batch.chapters()) chapters += chapter(user, zone, limit, event);
        for (SessionEvent event : batch.sessions()) sessions += session(user, zone, limit, event);
        if (notificationTriggerService != null && (pages + chapters + sessions) > 0) {
            try {
                notificationTriggerService.onReadingSynced(user, pages, chapters, sessions, zone);
            } catch (Exception ignored) {}
        }
        return new SyncResult(pages, chapters, sessions);
    }

    private int page(UUID user, ZoneId zone, Instant limit, PageEvent event) {
        if (alreadyRecorded("page_read_events", user, event.eventId())) return 0;
        LocalDate date = eventDate(event.observedAt(), zone, limit);
        String location = event.location().trim();
        if (event.format() == PageFormat.PDF && !location.matches("[1-9][0-9]{0,8}")) {
            throw invalid("PDF location must be a positive page number");
        }
        var file = jdbc.sql("""
                SELECT f.id FROM book_files f JOIN books b ON b.id = f.book_id
                WHERE f.id = :file AND b.id = :book AND b.created_by = :user AND f.file_format = :format
                """).param("file", event.fileId()).param("book", event.bookId()).param("user", user)
                .param("format", event.format().name()).query(UUID.class).optional();
        if (file.isEmpty()) throw invalid("Book file is unavailable");
        return jdbc.sql("""
                INSERT INTO page_read_events
                (user_id, event_id, book_id, file_id, location, format, observed_at, activity_date, active_seconds)
                VALUES (:user, :event, :book, :file, :location, :format, :observed, :date, :seconds)
                ON CONFLICT DO NOTHING
                """).param("user", user).param("event", event.eventId()).param("book", event.bookId())
                .param("file", event.fileId()).param("location", location).param("format", event.format().name())
                .param("observed", event.observedAt().atOffset(ZoneOffset.UTC)).param("date", date)
                .param("seconds", event.activeSeconds()).update();
    }

    private int chapter(UUID user, ZoneId zone, Instant limit, ChapterEvent event) {
        if (alreadyRecorded("chapter_completions", user, event.eventId())) return 0;
        LocalDate date = eventDate(event.completedAt(), zone, limit);
        long duration = jdbc.sql("""
                SELECT t.duration_ms FROM audiobook_tracks t JOIN audiobooks a ON a.id = t.audiobook_id
                WHERE t.id = :chapter AND a.id = :audiobook AND a.user_id = :user AND t.duration_ms > 0
                """).param("chapter", event.chapterId()).param("audiobook", event.audiobookId())
                .param("user", user).query(Long.class).optional()
                .orElseThrow(() -> invalid("Audiobook chapter metadata is unavailable"));
        if (event.coveredContentMillis() > duration || event.coveredContentMillis() < duration - duration / 10) {
            throw invalid("Chapter coverage must be between 90 and 100 percent");
        }
        int percent = (int) Math.floor(100.0 * event.coveredContentMillis() / duration);
        return jdbc.sql("""
                INSERT INTO chapter_completions
                (user_id, event_id, audiobook_id, chapter_id, completed_at, activity_date, coverage_percent)
                VALUES (:user, :event, :audiobook, :chapter, :completed, :date, :percent)
                ON CONFLICT DO NOTHING
                """).param("user", user).param("event", event.eventId()).param("audiobook", event.audiobookId())
                .param("chapter", event.chapterId()).param("completed", event.completedAt().atOffset(ZoneOffset.UTC))
                .param("date", date).param("percent", percent).update();
    }

    private int session(UUID user, ZoneId zone, Instant limit, SessionEvent event) {
        if (alreadyRecorded("activity_sessions", user, event.eventId())) return 0;
        LocalDate date = eventDate(event.startedAt(), zone, limit);
        long elapsed = Duration.between(event.startedAt(), event.endedAt()).toSeconds();
        if (elapsed < event.durationSeconds() || elapsed > 86400 || event.endedAt().isAfter(limit)
                || event.endedAt().isAfter(date.plusDays(1).atStartOfDay(zone).toInstant())) {
            throw invalid("Upload each active session segment within a single calendar day");
        }
        String ownershipQuery = event.kind() == ActivityType.READING
                ? "SELECT id FROM books WHERE id = :book AND created_by = :user"
                : "SELECT id FROM audiobooks WHERE id = :book AND user_id = :user";
        if (jdbc.sql(ownershipQuery).param("book", event.bookId()).param("user", user)
                .query(UUID.class).optional().isEmpty()) {
            throw invalid("Session book is unavailable");
        }
        return jdbc.sql("""
                INSERT INTO activity_sessions
                (user_id, event_id, book_id, kind, started_at, ended_at, duration_seconds, activity_date)
                VALUES (:user, :event, :book, :kind, :started, :ended, :seconds, :date)
                ON CONFLICT DO NOTHING
                """).param("user", user).param("event", event.eventId()).param("book", event.bookId())
                .param("kind", event.kind().name()).param("started", event.startedAt().atOffset(ZoneOffset.UTC))
                .param("ended", event.endedAt().atOffset(ZoneOffset.UTC))
                .param("seconds", event.durationSeconds()).param("date", date).update();
    }

    private boolean alreadyRecorded(String table, UUID user, UUID event) {
        return jdbc.sql("SELECT EXISTS (SELECT 1 FROM " + table + " WHERE user_id = :user AND event_id = :event)")
                .param("user", user).param("event", event).query(Boolean.class).single();
    }

    public List<ActivityRow> events(UUID user, LocalDate from, LocalDate through, int offset) {
        if (from.getYear() < 2000 || through.getYear() > 9998 || through.isBefore(from)
                || java.time.temporal.ChronoUnit.DAYS.between(from, through) > 366 || offset < 0) {
            throw invalid("Invalid activity range");
        }
        return jdbc.sql("""
                WITH events AS (
                    SELECT p.event_id, p.activity_date, p.format AS kind, p.book_id,
                           b.title, p.file_id, p.location, p.observed_at AS stamp, 0 AS seconds, NULL::INTEGER AS coverage_percent
                    FROM page_read_events p LEFT JOIN books b ON b.id = p.book_id
                    WHERE p.user_id = :user AND p.activity_date BETWEEN :from AND :through
                    UNION ALL
                    SELECT c.event_id, c.activity_date, 'CHAPTER', c.audiobook_id,
                           concat_ws(' · ', a.title, t.chapter_title), c.chapter_id, NULL, c.completed_at, 0, c.coverage_percent
                    FROM chapter_completions c
                    LEFT JOIN audiobooks a ON a.id = c.audiobook_id
                    LEFT JOIN audiobook_tracks t ON t.id = c.chapter_id
                    WHERE c.user_id = :user AND c.activity_date BETWEEN :from AND :through
                    UNION ALL
                    SELECT s.event_id, s.activity_date, s.kind, s.book_id,
                           coalesce(b.title, a.title), NULL, NULL, s.started_at, s.duration_seconds, NULL::INTEGER
                    FROM activity_sessions s
                    LEFT JOIN books b ON s.kind = 'READING' AND b.id = s.book_id
                    LEFT JOIN audiobooks a ON s.kind = 'LISTENING' AND a.id = s.book_id
                    WHERE s.user_id = :user AND s.activity_date BETWEEN :from AND :through
                )
                SELECT * FROM events ORDER BY stamp, kind, event_id LIMIT 250 OFFSET :offset
                """).param("user", user).param("from", from).param("through", through).param("offset", offset)
                .query((row, index) -> new ActivityRow(row.getObject(1, UUID.class),
                        row.getObject(2, LocalDate.class), row.getString(3), row.getObject(4, UUID.class),
                        row.getString(5), row.getObject(6, UUID.class), row.getString(7),
                        row.getObject(8, java.time.OffsetDateTime.class).toInstant(), row.getInt(9), row.getObject(10, Integer.class))).list();
    }


    public List<Day> days(UUID user, LocalDate first, int count) {
        if (first.getYear() < 2000 || first.getYear() > 9998) throw invalid("Invalid activity date");
        var totals = jdbc.sql("""
                SELECT activity_date, pages_read, epub_locations, chapters_listened, reading_seconds, listening_seconds
                FROM daily_activity_summary
                WHERE user_id = :user AND activity_date >= :first AND activity_date < :end
                """).param("user", user).param("first", first).param("end", first.plusDays(count))
                .query((row, index) -> new Day(row.getObject(1, LocalDate.class), row.getLong(2), row.getLong(3),
                        row.getLong(4), row.getLong(5), row.getLong(6))).list();
        return IntStream.range(0, count).mapToObj(first::plusDays)
                .map(day -> totals.stream().filter(total -> total.date().equals(day)).findFirst()
                        .orElseGet(() -> new Day(day, 0, 0, 0, 0, 0))).toList();
    }

    private static LocalDate eventDate(Instant instant, ZoneId zone, Instant limit) {
        if (instant.isBefore(Instant.parse("2000-01-01T00:00:00Z")) || instant.isAfter(limit)) {
            throw invalid("Activity timestamp is out of range");
        }
        return instant.atZone(zone).toLocalDate();
    }

    private static ResponseStatusException invalid(String message) {
        return new ResponseStatusException(HttpStatus.BAD_REQUEST, message);
    }
}
