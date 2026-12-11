package com.readingsanctuary.api.analytics.service;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.springframework.jdbc.core.simple.JdbcClient;

import com.readingsanctuary.api.analytics.entity.ReadingActivitySession;
import com.readingsanctuary.api.analytics.enums.ActivityType;
import com.readingsanctuary.api.audiobook.entity.AudiobookListeningSession;
import com.readingsanctuary.api.book.entity.Book;

/**
 * Shared statistical attribution helpers ensuring cross-midnight sessions split
 * cleanly across user-local calendar days and reconciling supplementary V30 /
 * audiobook listening sources with V8 analytics sessions without double counting.
 */
final class ActivityReconciliationSupport {

    private ActivityReconciliationSupport() {}

    static void allocateSessionAcrossLocalDays(
            ReadingActivitySession session,
            ZoneId zone,
            Map<LocalDate, long[]> dayBuckets) {
        if (session == null || session.getStartedAt() == null) return;
        int totalSeconds = Math.max(0, session.getDurationSeconds());
        int totalPages = Math.max(0, session.getPagesAdvanced());

        OffsetDateTime started = session.getStartedAt();
        LocalDate startDay = started.atZoneSameInstant(zone).toLocalDate();

        OffsetDateTime ended = session.getEndedAt() != null
                ? session.getEndedAt()
                : started.plusSeconds(totalSeconds);
        LocalDate endDay = ended.atZoneSameInstant(zone).toLocalDate();

        if (!endDay.isAfter(startDay) || totalSeconds == 0) {
            addToBucket(dayBuckets, startDay, session.getActivityType(), totalSeconds, totalPages);
            return;
        }

        long spanSeconds = Math.max(1, Duration.between(started, ended).getSeconds());
        long remainingSeconds = totalSeconds;
        int remainingPages = totalPages;

        LocalDate cur = startDay;
        while (!cur.isAfter(endDay)) {
            OffsetDateTime dayStart = cur.atStartOfDay(zone).toOffsetDateTime();
            OffsetDateTime dayEnd = cur.plusDays(1).atStartOfDay(zone).toOffsetDateTime();
            OffsetDateTime sliceStart = started.isAfter(dayStart) ? started : dayStart;
            OffsetDateTime sliceEnd = ended.isBefore(dayEnd) ? ended : dayEnd;
            long sliceSpan = Math.max(0, Duration.between(sliceStart, sliceEnd).getSeconds());

            int allocatedSec = cur.equals(endDay)
                    ? (int) remainingSeconds
                    : (int) Math.min(remainingSeconds, Math.round((double) totalSeconds * sliceSpan / spanSeconds));
            int allocatedPages = cur.equals(endDay)
                    ? remainingPages
                    : (int) Math.min(remainingPages, Math.round((double) totalPages * sliceSpan / spanSeconds));

            addToBucket(dayBuckets, cur, session.getActivityType(), allocatedSec, allocatedPages);
            remainingSeconds = Math.max(0, remainingSeconds - allocatedSec);
            remainingPages = Math.max(0, remainingPages - allocatedPages);
            cur = cur.plusDays(1);
        }
    }

    private static void addToBucket(
            Map<LocalDate, long[]> dayBuckets,
            LocalDate day,
            ActivityType type,
            long seconds,
            int pages) {
        long[] agg = dayBuckets.computeIfAbsent(day, k -> new long[4]); // [readingSec, audioSec, ttsSec, pages]
        if (type != null) {
            switch (type) {
                case READING -> agg[0] += seconds;
                case AUDIOBOOK -> agg[1] += seconds;
                case TTS -> agg[2] += seconds;
            }
        }
        agg[3] += pages;
    }

    static List<SupplementDayRow> fetchSupplementaryDailyTotals(
            JdbcClient jdbc,
            UUID userId,
            LocalDate startDate,
            LocalDate endDate) {
        if (jdbc == null) return List.of();
        try {
            return jdbc.sql("""
                    SELECT activity_date, pages_read, epub_locations, chapters_listened, reading_seconds, listening_seconds
                    FROM daily_activity_summary
                    WHERE user_id = :user AND activity_date >= :start AND activity_date <= :end
                    """)
                    .param("user", userId)
                    .param("start", startDate)
                    .param("end", endDate)
                    .query((rs, rowNum) -> new SupplementDayRow(
                            rs.getObject("activity_date", LocalDate.class),
                            rs.getLong("pages_read"),
                            rs.getLong("epub_locations"),
                            rs.getLong("chapters_listened"),
                            rs.getLong("reading_seconds"),
                            rs.getLong("listening_seconds")))
                    .list();
        } catch (Exception ignored) {
            return List.of();
        }
    }

    /**
     * Merges V30 daily_activity_summary into V8 per-day buckets using a non-double-counting
     * high-water mark per day & modality.
     */
    static void mergeSupplementaryDays(
            Map<LocalDate, long[]> dayBuckets,
            List<SupplementDayRow> rows) {
        for (SupplementDayRow row : rows) {
            if (row.date() == null) continue;
            long[] agg = dayBuckets.computeIfAbsent(row.date(), k -> new long[4]);
            if (row.readingSeconds() > agg[0]) {
                agg[0] = row.readingSeconds();
            }
            long currentAudio = agg[1] + agg[2];
            if (row.listeningSeconds() > currentAudio) {
                agg[1] += (row.listeningSeconds() - currentAudio);
            }
            long loggedPages = row.pagesRead() + row.epubLocations();
            if (loggedPages > agg[3]) {
                agg[3] = loggedPages;
            }
        }
    }

    static void mergeAudiobookSessions(
            Map<LocalDate, long[]> dayBuckets,
            List<AudiobookListeningSession> sessions,
            ZoneId zone,
            LocalDate startInclusive,
            LocalDate endInclusive) {
        if (sessions == null || sessions.isEmpty()) return;
        Map<LocalDate, Long> rawByDay = new LinkedHashMap<>();
        for (AudiobookListeningSession s : sessions) {
            if (s.getStartedAt() == null) continue;
            LocalDate day = s.getStartedAt().atZoneSameInstant(zone).toLocalDate();
            if (startInclusive != null && day.isBefore(startInclusive)) continue;
            if (endInclusive != null && day.isAfter(endInclusive)) continue;
            long sec = Math.max(0L, s.getActualListeningMs() / 1000L);
            rawByDay.merge(day, sec, Long::sum);
        }
        for (var entry : rawByDay.entrySet()) {
            long[] agg = dayBuckets.computeIfAbsent(entry.getKey(), k -> new long[4]);
            if (entry.getValue() > agg[1]) {
                agg[1] = entry.getValue();
            }
        }
    }

    static String resolveAuthorName(Book book) {
        if (book == null) return "Unknown Author";
        String editionAuthor = book.getEditionAuthor();
        if (editionAuthor != null && !editionAuthor.isBlank()) {
            return editionAuthor;
        }
        return "Unknown Author";
    }

    record SupplementDayRow(
            LocalDate date,
            long pagesRead,
            long epubLocations,
            long chaptersListened,
            long readingSeconds,
            long listeningSeconds) {}
}
