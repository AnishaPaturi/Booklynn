package com.readingsanctuary.api.analytics.service;

import java.time.LocalDate;
import java.time.Month;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.format.TextStyle;
import java.util.*;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.readingsanctuary.api.analytics.dto.*;
import com.readingsanctuary.api.analytics.entity.ReadingActivitySession;
import com.readingsanctuary.api.analytics.enums.ActivityType;
import com.readingsanctuary.api.analytics.repository.ReadingActivitySessionRepository;
import com.readingsanctuary.api.audiobook.repository.AudiobookListeningSessionRepository;
import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.enums.ReadingStatus;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.bookhistory.entity.BookReadingHistory;
import com.readingsanctuary.api.bookhistory.repository.BookReadingHistoryRepository;

@Service
@Transactional(readOnly = true)
public class AnalyticsService {

    private final BookRepository bookRepository;
    private final ReadingActivitySessionRepository sessionRepository;
    private final ReadingStreakService streakService;

    @Autowired(required = false)
    private JdbcClient jdbcClient;

    @Autowired(required = false)
    private BookReadingHistoryRepository historyRepository;

    @Autowired(required = false)
    private AudiobookListeningSessionRepository audiobookSessionRepository;

    public AnalyticsService(
            BookRepository bookRepository,
            ReadingActivitySessionRepository sessionRepository,
            ReadingStreakService streakService) {
        this.bookRepository = bookRepository;
        this.sessionRepository = sessionRepository;
        this.streakService = streakService;
    }

    public AnalyticsOverviewResponse getOverview(UUID userId, LocalDate from, LocalDate to, ZoneId zoneId) {
        ZoneId zone = (zoneId != null) ? zoneId : ZoneOffset.UTC;

        long activeTotal = bookRepository.countByCreatedBy_IdAndReadingStatusNot(userId, ReadingStatus.DELETED);
        long completed = bookRepository.countByCreatedBy_IdAndReadingStatus(userId, ReadingStatus.COMPLETED);
        long currentlyReading = bookRepository.countByCreatedBy_IdAndReadingStatus(userId, ReadingStatus.CURRENTLY_READING);
        long toRead = bookRepository.countByCreatedBy_IdAndReadingStatus(userId, ReadingStatus.TO_READ);
        long dnf = bookRepository.countByCreatedBy_IdAndReadingStatus(userId, ReadingStatus.DNF);
        long totalBooks = (activeTotal > 0 || (completed + currentlyReading + toRead + dnf) == 0)
                ? activeTotal
                : bookRepository.countByCreatedBy_Id(userId);

        OffsetDateTime startOffset = (from != null)
                ? from.atStartOfDay(zone).toOffsetDateTime()
                : LocalDate.of(1970, 1, 1).atStartOfDay(zone).toOffsetDateTime();
        OffsetDateTime endOffset = (to != null)
                ? to.plusDays(1).atStartOfDay(zone).toOffsetDateTime().minusNanos(1)
                : LocalDate.of(2099, 12, 31).atStartOfDay(zone).toOffsetDateTime();

        List<Object[]> durationRows = sessionRepository.sumDurationByActivityType(userId, startOffset, endOffset);
        long readingSeconds = 0;
        long audiobookSeconds = 0;
        long ttsSeconds = 0;
        for (Object[] row : durationRows) {
            ActivityType type = (ActivityType) row[0];
            long secs = ((Number) row[1]).longValue();
            switch (type) {
                case READING -> readingSeconds += secs;
                case AUDIOBOOK -> audiobookSeconds += secs;
                case TTS -> ttsSeconds += secs;
            }
        }

        long pagesAdvanced = sessionRepository.sumPagesAdvanced(userId, startOffset, endOffset);

        if (jdbcClient != null || audiobookSessionRepository != null) {
            LocalDate startDate = from != null ? from : LocalDate.of(2000, 1, 1);
            LocalDate endDate = to != null ? to : LocalDate.now(zone);
            if (jdbcClient != null) {
                var suppRows = ActivityReconciliationSupport.fetchSupplementaryDailyTotals(
                        jdbcClient, userId, startDate, endDate);
                long suppReadingSec = 0;
                long suppListeningSec = 0;
                long suppPages = 0;
                for (var r : suppRows) {
                    suppReadingSec += r.readingSeconds();
                    suppListeningSec += r.listeningSeconds();
                    suppPages += r.pagesRead() + r.epubLocations();
                }
                readingSeconds = Math.max(readingSeconds, suppReadingSec);
                long v8Listening = audiobookSeconds + ttsSeconds;
                if (suppListeningSec > v8Listening) {
                    audiobookSeconds += (suppListeningSec - v8Listening);
                }
                pagesAdvanced = Math.max(pagesAdvanced, suppPages);
            }
            if (audiobookSessionRepository != null) {
                long directAudioSec = 0;
                for (var s : audiobookSessionRepository.findByUserIdOrderByStartedAtDesc(userId)) {
                    if (s.getStartedAt() == null) continue;
                    LocalDate day = s.getStartedAt().atZoneSameInstant(zone).toLocalDate();
                    if (!day.isBefore(startDate) && !day.isAfter(endDate)) {
                        directAudioSec += Math.max(0L, s.getActualListeningMs() / 1000L);
                    }
                }
                audiobookSeconds = Math.max(audiobookSeconds, directAudioSec);
            }
        }

        long readingMinutes = readingSeconds / 60;
        long audiobookMinutes = audiobookSeconds / 60;
        long ttsMinutes = ttsSeconds / 60;

        StreakResponse streaks = streakService.calculateStreaks(userId, zone);

        return new AnalyticsOverviewResponse(
                totalBooks,
                completed,
                currentlyReading,
                toRead,
                dnf,
                readingMinutes,
                audiobookMinutes,
                ttsMinutes,
                pagesAdvanced,
                streaks.currentStreak(),
                streaks.longestStreak()
        );
    }

    public ActivitySummaryResponse getActivity(
            UUID userId, String period, Integer targetYear, Integer targetMonth, ZoneId zoneId) {

        ZoneId zone = (zoneId != null) ? zoneId : ZoneOffset.UTC;
        LocalDate now = LocalDate.now(zone);
        int year = (targetYear != null) ? targetYear : now.getYear();
        String periodUpper = (period != null) ? period.toUpperCase(Locale.ROOT) : "MONTH";

        LocalDate startDate;
        LocalDate endDate;

        switch (periodUpper) {
            case "WEEK" -> {
                startDate = now.minusDays(6);
                endDate = now;
            }
            case "YEAR" -> {
                startDate = LocalDate.of(year, 1, 1);
                endDate = LocalDate.of(year, 12, 31);
            }
            default -> { // MONTH
                int month = (targetMonth != null) ? targetMonth : now.getMonthValue();
                startDate = LocalDate.of(year, month, 1);
                endDate = startDate.withDayOfMonth(startDate.lengthOfMonth());
            }
        }

        OffsetDateTime startOffset = startDate.minusDays(1).atStartOfDay(zone).toOffsetDateTime();
        OffsetDateTime endOffset = endDate.plusDays(1).atStartOfDay(zone).toOffsetDateTime().minusNanos(1);

        List<ReadingActivitySession> sessions =
                sessionRepository.findAllByUser_IdAndStartedAtBetweenOrderByStartedAtAsc(userId, startOffset, endOffset);

        // Group by local calendar date with cross-midnight attribution
        Map<LocalDate, long[]> dateAggregates = new HashMap<>(); // [readingSec, audioSec, ttsSec, pages]
        for (ReadingActivitySession s : sessions) {
            ActivityReconciliationSupport.allocateSessionAcrossLocalDays(s, zone, dateAggregates);
        }
        if (jdbcClient != null) {
            var suppRows = ActivityReconciliationSupport.fetchSupplementaryDailyTotals(
                    jdbcClient, userId, startDate, endDate);
            ActivityReconciliationSupport.mergeSupplementaryDays(dateAggregates, suppRows);
        }
        if (audiobookSessionRepository != null) {
            ActivityReconciliationSupport.mergeAudiobookSessions(
                    dateAggregates,
                    audiobookSessionRepository.findByUserIdOrderByStartedAtDesc(userId),
                    zone,
                    startDate,
                    endDate);
        }

        List<DailyActivityResponse> dailyList = new ArrayList<>();
        LocalDate cur = startDate;
        while (!cur.isAfter(endDate)) {
            long[] agg = dateAggregates.get(cur);
            long readingMin = (agg != null) ? agg[0] / 60 : 0;
            long audioMin = (agg != null) ? agg[1] / 60 : 0;
            long ttsMin = (agg != null) ? agg[2] / 60 : 0;
            long totalSec = (agg != null) ? (agg[0] + agg[1] + agg[2]) : 0;
            int pages = (agg != null) ? (int) agg[3] : 0;
            boolean active = totalSec >= ReadingStreakService.MINIMUM_ACTIVE_MINUTES * 60L || pages >= 1;

            dailyList.add(new DailyActivityResponse(cur, readingMin, audioMin, ttsMin, pages, active));
            cur = cur.plusDays(1);
        }

        return new ActivitySummaryResponse(periodUpper, year, dailyList);
    }

    public ReadingPaceResponse getReadingPace(UUID userId, Integer year, LocalDate from, LocalDate to) {
        return getReadingPace(userId, year, from, to, ZoneOffset.UTC);
    }

    public ReadingPaceResponse getReadingPace(UUID userId, Integer year, LocalDate from, LocalDate to, ZoneId zoneId) {
        ZoneId zone = (zoneId != null) ? zoneId : ZoneOffset.UTC;
        LocalDate start = (from != null)
                ? from
                : (year != null ? LocalDate.of(year, 1, 1) : LocalDate.now(zone).withDayOfYear(1));
        LocalDate end = (to != null)
                ? to
                : (year != null ? LocalDate.of(year, 12, 31) : LocalDate.now(zone));

        OffsetDateTime startOffset = start.atStartOfDay(zone).toOffsetDateTime();
        OffsetDateTime endOffset = end.plusDays(1).atStartOfDay(zone).toOffsetDateTime().minusNanos(1);

        List<ReadingActivitySession> sessions =
                sessionRepository.findAllByUser_IdAndStartedAtBetweenOrderByStartedAtAsc(userId, startOffset, endOffset);

        Map<LocalDate, long[]> dayBuckets = new HashMap<>();
        for (ReadingActivitySession s : sessions) {
            if (s.getActivityType() == ActivityType.READING) {
                ActivityReconciliationSupport.allocateSessionAcrossLocalDays(s, zone, dayBuckets);
            }
        }
        if (jdbcClient != null) {
            var supp = ActivityReconciliationSupport.fetchSupplementaryDailyTotals(jdbcClient, userId, start, end);
            for (var r : supp) {
                long[] agg = dayBuckets.computeIfAbsent(r.date(), k -> new long[4]);
                agg[0] = Math.max(agg[0], r.readingSeconds());
                agg[3] = Math.max(agg[3], r.pagesRead() + r.epubLocations());
            }
        }

        int activeDaysCount = 0;
        long totalReadingSeconds = 0;
        long totalPages = 0;
        for (var entry : dayBuckets.entrySet()) {
            LocalDate d = entry.getKey();
            if (d.isBefore(start) || d.isAfter(end)) continue;
            long[] agg = entry.getValue();
            if (agg[0] > 0 || agg[3] > 0) {
                activeDaysCount++;
                totalReadingSeconds += agg[0];
                totalPages += agg[3];
            }
        }

        long totalReadingMinutes = totalReadingSeconds / 60;
        double pagesPerDay = activeDaysCount > 0 ? (double) totalPages / activeDaysCount : 0.0;
        double minutesPerDay = activeDaysCount > 0 ? (double) totalReadingMinutes / activeDaysCount : 0.0;

        return new ReadingPaceResponse(
                Math.round(pagesPerDay * 10.0) / 10.0,
                Math.round(minutesPerDay * 10.0) / 10.0,
                activeDaysCount,
                totalPages,
                totalReadingMinutes
        );
    }

    public BooksCompletedResponse getBooksCompleted(UUID userId, int year) {
        LocalDate startOfYear = LocalDate.of(year, 1, 1);
        LocalDate endOfYear = LocalDate.of(year, 12, 31);

        List<Book> completedBooks = bookRepository.findCompletedBooksBetween(userId, startOfYear, endOfYear);
        Map<Integer, Integer> monthCounts = new HashMap<>();
        Set<String> seenCompletions = new HashSet<>();
        int totalCompleted = 0;
        for (Book b : completedBooks) {
            if (b.getCompletedAt() != null) {
                String key = (b.getId() != null ? b.getId().toString() : b.getTitle()) + ":" + b.getCompletedAt();
                if (seenCompletions.add(key)) {
                    int m = b.getCompletedAt().getMonthValue();
                    monthCounts.put(m, monthCounts.getOrDefault(m, 0) + 1);
                    totalCompleted++;
                }
            }
        }
        if (historyRepository != null) {
            OffsetDateTime histStart = startOfYear.atStartOfDay().atOffset(ZoneOffset.UTC);
            OffsetDateTime histEnd = endOfYear.plusDays(1).atStartOfDay().atOffset(ZoneOffset.UTC).minusNanos(1);
            for (BookReadingHistory h : historyRepository.findCompletedHistoryBetween(
                    userId, histStart, histEnd, ReadingStatus.DELETED)) {
                Book b = h.getBook();
                if (b == null || h.getChangedAt() == null) continue;
                LocalDate histDate = h.getChangedAt().toLocalDate();
                String key = (b.getId() != null ? b.getId().toString() : b.getTitle()) + ":" + histDate;
                if (seenCompletions.add(key)) {
                    int m = histDate.getMonthValue();
                    monthCounts.put(m, monthCounts.getOrDefault(m, 0) + 1);
                    totalCompleted++;
                }
            }
        }

        List<BooksCompletedResponse.MonthlyCompletedBooks> breakdown = new ArrayList<>();
        for (int m = 1; m <= 12; m++) {
            String name = Month.of(m).getDisplayName(TextStyle.SHORT, Locale.ENGLISH);
            breakdown.add(new BooksCompletedResponse.MonthlyCompletedBooks(
                    m, name, monthCounts.getOrDefault(m, 0)));
        }

        return new BooksCompletedResponse(year, totalCompleted, breakdown);
    }

    public GenreAnalyticsResponse getGenres(UUID userId, Integer year) {
        LocalDate start = (year != null) ? LocalDate.of(year, 1, 1) : null;
        LocalDate end = (year != null) ? LocalDate.of(year, 12, 31) : null;

        List<Object[]> rows = bookRepository.countCompletedBooksByGenre(userId, start, end);
        long totalCompleted = bookRepository.countCompletedBooksBetween(userId, start, end);

        List<GenreAnalyticsResponse.GenreData> genres = new ArrayList<>();
        for (Object[] row : rows) {
            String name = (String) row[0];
            long count = ((Number) row[1]).longValue();
            double pct = totalCompleted > 0 ? ((double) count / totalCompleted) * 100.0 : 0.0;
            genres.add(new GenreAnalyticsResponse.GenreData(name, count, Math.round(pct * 10.0) / 10.0));
        }

        return new GenreAnalyticsResponse(year, genres);
    }

    public AuthorAnalyticsResponse getAuthors(UUID userId, Integer year) {
        LocalDate start = (year != null) ? LocalDate.of(year, 1, 1) : null;
        LocalDate end = (year != null) ? LocalDate.of(year, 12, 31) : null;

        List<Object[]> rows = bookRepository.countCompletedBooksByAuthor(userId, start, end);
        long totalCompleted = bookRepository.countCompletedBooksBetween(userId, start, end);

        List<AuthorAnalyticsResponse.AuthorData> authors = new ArrayList<>();
        for (Object[] row : rows) {
            String name = (String) row[0];
            long count = ((Number) row[1]).longValue();
            double pct = totalCompleted > 0 ? ((double) count / totalCompleted) * 100.0 : 0.0;
            authors.add(new AuthorAnalyticsResponse.AuthorData(name, count, Math.round(pct * 10.0) / 10.0));
        }

        return new AuthorAnalyticsResponse(year, authors);
    }

    public ListeningAnalyticsResponse getListening(UUID userId, Integer year) {
        LocalDate start = (year != null) ? LocalDate.of(year, 1, 1) : LocalDate.of(1970, 1, 1);
        LocalDate end = (year != null) ? LocalDate.of(year, 12, 31) : LocalDate.of(2099, 12, 31);
        OffsetDateTime startOffset = start.atStartOfDay().atOffset(ZoneOffset.UTC);
        OffsetDateTime endOffset = end.plusDays(1).atStartOfDay().atOffset(ZoneOffset.UTC).minusNanos(1);

        List<Object[]> durationRows = sessionRepository.sumDurationByActivityType(userId, startOffset, endOffset);
        List<Object[]> sessionCounts = sessionRepository.countSessionsByActivityType(userId, startOffset, endOffset);

        long audiobookMins = 0;
        long ttsMins = 0;
        long audiobookSessions = 0;
        long ttsSessions = 0;

        for (Object[] row : durationRows) {
            ActivityType type = (ActivityType) row[0];
            long mins = ((Number) row[1]).longValue() / 60;
            if (type == ActivityType.AUDIOBOOK) audiobookMins = mins;
            if (type == ActivityType.TTS) ttsMins = mins;
        }

        for (Object[] row : sessionCounts) {
            ActivityType type = (ActivityType) row[0];
            long count = ((Number) row[1]).longValue();
            if (type == ActivityType.AUDIOBOOK) audiobookSessions = count;
            if (type == ActivityType.TTS) ttsSessions = count;
        }

        return new ListeningAnalyticsResponse(
                new ListeningAnalyticsResponse.ListeningCategoryData(audiobookMins, audiobookSessions),
                new ListeningAnalyticsResponse.ListeningCategoryData(ttsMins, ttsSessions),
                audiobookMins + ttsMins
        );
    }
}
