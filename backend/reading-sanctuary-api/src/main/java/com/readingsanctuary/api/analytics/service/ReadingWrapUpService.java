package com.readingsanctuary.api.analytics.service;

import java.time.LocalDate;
import java.time.Month;
import java.time.ZoneOffset;
import java.time.format.TextStyle;
import java.util.*;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.readingsanctuary.api.analytics.dto.YearlyWrapUpResponse;
import com.readingsanctuary.api.analytics.enums.ActivityType;
import com.readingsanctuary.api.analytics.repository.ReadingActivitySessionRepository;
import com.readingsanctuary.api.audiobook.repository.AudiobookListeningSessionRepository;
import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.enums.ReadingStatus;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.bookhistory.repository.BookReadingHistoryRepository;

@Service
@Transactional(readOnly = true)
public class ReadingWrapUpService {

    private final BookRepository bookRepository;
    private final ReadingActivitySessionRepository sessionRepository;

    @Autowired(required = false)
    private JdbcClient jdbcClient;

    @Autowired(required = false)
    private BookReadingHistoryRepository historyRepository;

    @Autowired(required = false)
    private AudiobookListeningSessionRepository audiobookSessionRepository;

    public ReadingWrapUpService(
            BookRepository bookRepository,
            ReadingActivitySessionRepository sessionRepository) {
        this.bookRepository = bookRepository;
        this.sessionRepository = sessionRepository;
    }

    public YearlyWrapUpResponse generateWrapUp(UUID userId, int year) {
        return generateWrapUp(userId, year, null, ZoneOffset.UTC);
    }

    public YearlyWrapUpResponse generateWrapUp(UUID userId, int year, Integer month, java.time.ZoneId zone) {
        LocalDate start = LocalDate.of(year, month == null ? 1 : month, 1);
        LocalDate endExclusive = month == null ? start.plusYears(1) : start.plusMonths(1);
        LocalDate end = endExclusive.minusDays(1);
        var sessions = sessionRepository.findAllByUser_IdAndStartedAtBetweenOrderByStartedAtAsc(
                userId, start.atStartOfDay(zone).toOffsetDateTime(),
                endExclusive.atStartOfDay(zone).toOffsetDateTime().minusNanos(1));

        var dayBuckets = new TreeMap<LocalDate, long[]>();
        var byBook = new TreeMap<String, Long>();
        for (var session : sessions) {
            ActivityReconciliationSupport.allocateSessionAcrossLocalDays(session, zone, dayBuckets);
            long duration = Math.max(0, session.getDurationSeconds());
            if (duration > 0 && session.getBook() != null && session.getActivityType() == ActivityType.READING) {
                byBook.merge(session.getBook().getTitle(), duration, Long::sum);
            }
        }
        if (jdbcClient != null) {
            var supp = ActivityReconciliationSupport.fetchSupplementaryDailyTotals(jdbcClient, userId, start, end);
            ActivityReconciliationSupport.mergeSupplementaryDays(dayBuckets, supp);
        }
        if (audiobookSessionRepository != null) {
            ActivityReconciliationSupport.mergeAudiobookSessions(
                    dayBuckets,
                    audiobookSessionRepository.findByUserIdOrderByStartedAtDesc(userId),
                    zone,
                    start,
                    end);
        }

        long readingSeconds = 0;
        long audiobookSeconds = 0;
        long ttsSeconds = 0;
        long pages = 0;
        var daily = new TreeMap<LocalDate, Long>();
        var monthly = new TreeMap<Integer, Long>();
        for (var entry : dayBuckets.entrySet()) {
            LocalDate day = entry.getKey();
            if (day.isBefore(start) || day.isAfter(end)) continue;
            long[] agg = entry.getValue();
            readingSeconds += agg[0];
            audiobookSeconds += agg[1];
            ttsSeconds += agg[2];
            pages += agg[3];
            long dayTotalSec = agg[0] + agg[1] + agg[2];
            if (dayTotalSec > 0 || agg[3] > 0) {
                daily.merge(day, dayTotalSec, Long::sum);
                monthly.merge(day.getMonthValue(), dayTotalSec, Long::sum);
            }
        }

        int longest = 0;
        int streak = 0;
        LocalDate lastDay = null;
        for (var day : daily.keySet()) {
            streak = lastDay != null && lastDay.plusDays(1).equals(day) ? streak + 1 : 1;
            longest = Math.max(longest, streak);
            lastDay = day;
        }
        var busiest = daily.entrySet().stream().max(Map.Entry.comparingByValue()).orElse(null);
        var topMonth = monthly.entrySet().stream().max(Map.Entry.comparingByValue()).orElse(null);

        Map<String, YearlyWrapUpResponse.CompletedBook> timelineMap = new LinkedHashMap<>();
        bookRepository.findCompletedBooksBetween(userId, start, end).stream()
                .filter(book -> book.getCompletedAt() != null)
                .sorted(Comparator.comparing(Book::getCompletedAt).thenComparing(Book::getTitle))
                .forEach(book -> timelineMap.putIfAbsent(
                        book.getTitle() + ":" + book.getCompletedAt(),
                        new YearlyWrapUpResponse.CompletedBook(book.getTitle(), book.getCompletedAt())));
        if (historyRepository != null) {
            for (var h : historyRepository.findCompletedHistoryBetween(
                    userId,
                    start.atStartOfDay(zone).toOffsetDateTime(),
                    endExclusive.atStartOfDay(zone).toOffsetDateTime().minusNanos(1),
                    ReadingStatus.DELETED)) {
                if (h.getBook() == null || h.getChangedAt() == null) continue;
                LocalDate d = h.getChangedAt().atZoneSameInstant(zone).toLocalDate();
                String title = h.getBook().getTitle();
                timelineMap.putIfAbsent(title + ":" + d, new YearlyWrapUpResponse.CompletedBook(title, d));
            }
        }
        var timeline = timelineMap.values().stream()
                .sorted(Comparator.comparing(YearlyWrapUpResponse.CompletedBook::date)
                        .thenComparing(YearlyWrapUpResponse.CompletedBook::title))
                .toList();

        var genres = bookRepository.countCompletedBooksByGenre(userId, start, end);
        var authors = bookRepository.countCompletedBooksByAuthor(userId, start, end);
        return new YearlyWrapUpResponse(
                year, timeline.size(),
                readingSeconds / 60,
                audiobookSeconds / 60,
                ttsSeconds / 60,
                pages, genres.isEmpty() ? null : (String) genres.getFirst()[0],
                authors.isEmpty() ? null : (String) authors.getFirst()[0],
                longest, topMonth == null ? null : Month.of(topMonth.getKey()).getDisplayName(TextStyle.FULL, Locale.ENGLISH),
                timeline.size() / (month == null ? 12.0 : 1.0), month, daily.size(),
                busiest == null ? null : busiest.getKey().toString(),
                busiest == null ? 0 : busiest.getValue() / 60,
                byBook.entrySet().stream().max(Map.Entry.comparingByValue()).map(Map.Entry::getKey).orElse(null),
                timeline, monthly.entrySet().stream()
                        .map(entry -> new YearlyWrapUpResponse.MonthlyActivity(entry.getKey(), entry.getValue() / 60))
                        .toList());
    }
}
