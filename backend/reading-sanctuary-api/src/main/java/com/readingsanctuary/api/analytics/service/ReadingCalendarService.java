package com.readingsanctuary.api.analytics.service;

import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.YearMonth;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.*;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.readingsanctuary.api.analytics.dto.CalendarDayResponse;
import com.readingsanctuary.api.analytics.dto.CalendarDayResponse.CalendarBookActivity;
import com.readingsanctuary.api.analytics.dto.CalendarMonthResponse;
import com.readingsanctuary.api.analytics.entity.ReadingActivitySession;
import com.readingsanctuary.api.analytics.repository.ReadingActivitySessionRepository;
import com.readingsanctuary.api.audiobook.repository.AudiobookListeningSessionRepository;
import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.repository.BookRepository;

@Service
@Transactional(readOnly = true)
public class ReadingCalendarService {

    private final ReadingActivitySessionRepository sessionRepository;

    @Autowired(required = false)
    private BookRepository bookRepository;

    @Autowired(required = false)
    private JdbcClient jdbcClient;

    @Autowired(required = false)
    private AudiobookListeningSessionRepository audiobookSessionRepository;

    public ReadingCalendarService(ReadingActivitySessionRepository sessionRepository) {
        this.sessionRepository = sessionRepository;
    }

    public CalendarMonthResponse getMonthCalendar(UUID userId, Integer yearParam, Integer monthParam, ZoneId zoneId) {
        ZoneId zone = (zoneId != null) ? zoneId : ZoneOffset.UTC;
        LocalDate today = LocalDate.now(zone);

        int year = (yearParam != null) ? yearParam : today.getYear();
        int month = (monthParam != null) ? monthParam : today.getMonthValue();
        YearMonth yearMonth = YearMonth.of(year, month);
        int daysInMonth = yearMonth.lengthOfMonth();
        LocalDate monthStart = yearMonth.atDay(1);
        LocalDate monthEnd = yearMonth.atEndOfMonth();

        OffsetDateTime startOffset = monthStart.minusDays(1).atStartOfDay(zone).toOffsetDateTime();
        OffsetDateTime endOffset = monthEnd.plusDays(2).atStartOfDay(zone).toOffsetDateTime();
        List<ReadingActivitySession> windowSessions =
                sessionRepository.findAllByUser_IdAndStartedAtBetweenOrderByStartedAtAsc(
                        userId, startOffset, endOffset);

        // Allocate sessions by local date (including cross-midnight slices)
        Map<LocalDate, long[]> dayBuckets = new HashMap<>();
        Map<LocalDate, Map<UUID, CalendarBookActivityAccumulator>> booksByDate = new HashMap<>();
        for (ReadingActivitySession s : windowSessions) {
            ActivityReconciliationSupport.allocateSessionAcrossLocalDays(s, zone, dayBuckets);
            LocalDate sessionDate = s.getStartedAt().atZoneSameInstant(zone).toLocalDate();
            if (sessionDate.getYear() == year && sessionDate.getMonthValue() == month && s.getBook() != null) {
                Book book = s.getBook();
                var map = booksByDate.computeIfAbsent(sessionDate, k -> new LinkedHashMap<>());
                CalendarBookActivityAccumulator acc = map.computeIfAbsent(book.getId(), id ->
                        new CalendarBookActivityAccumulator(
                                id.toString(),
                                book.getTitle(),
                                ActivityReconciliationSupport.resolveAuthorName(book)));
                acc.pages += s.getPagesAdvanced();
                acc.seconds += s.getDurationSeconds();
            }
        }

        if (jdbcClient != null) {
            var supp = ActivityReconciliationSupport.fetchSupplementaryDailyTotals(
                    jdbcClient, userId, monthStart, monthEnd);
            ActivityReconciliationSupport.mergeSupplementaryDays(dayBuckets, supp);
        }
        if (audiobookSessionRepository != null) {
            ActivityReconciliationSupport.mergeAudiobookSessions(
                    dayBuckets,
                    audiobookSessionRepository.findByUserIdOrderByStartedAtDesc(userId),
                    zone,
                    monthStart,
                    monthEnd);
        }

        // Surface historical book completion dates on the calendar without fabricating session minutes
        Map<LocalDate, List<Book>> completedByDate = new HashMap<>();
        if (bookRepository != null) {
            for (Book b : bookRepository.findCompletedBooksBetween(userId, monthStart, monthEnd)) {
                if (b.getCompletedAt() != null) {
                    completedByDate.computeIfAbsent(b.getCompletedAt(), k -> new ArrayList<>()).add(b);
                }
            }
        }

        List<CalendarDayResponse> daysList = new ArrayList<>(daysInMonth);
        int totalDaysRead = 0;
        int totalDaysMissed = 0;
        int totalPages = 0;
        int totalMinutes = 0;
        int bestStreakInMonth = 0;
        int currentRun = 0;

        for (int day = 1; day <= daysInMonth; day++) {
            LocalDate date = LocalDate.of(year, month, day);
            boolean isToday = date.equals(today);
            boolean isFuture = date.isAfter(today);

            long[] agg = dayBuckets.get(date);
            int dayPages = agg != null ? (int) agg[3] : 0;
            int daySeconds = agg != null ? (int) (agg[0] + agg[1] + agg[2]) : 0;

            Map<UUID, CalendarBookActivityAccumulator> booksMap = new LinkedHashMap<>(
                    booksByDate.getOrDefault(date, Collections.emptyMap()));
            for (Book completed : completedByDate.getOrDefault(date, Collections.emptyList())) {
                booksMap.computeIfAbsent(completed.getId(), id ->
                        new CalendarBookActivityAccumulator(
                                id.toString(),
                                completed.getTitle(),
                                ActivityReconciliationSupport.resolveAuthorName(completed)));
            }

            int dayMinutes = daySeconds / 60;
            boolean hasRead = dayPages > 0 || dayMinutes > 0 || !booksMap.isEmpty();

            if (!isFuture) {
                if (hasRead) {
                    totalDaysRead++;
                    currentRun++;
                    if (currentRun > bestStreakInMonth) {
                        bestStreakInMonth = currentRun;
                    }
                } else {
                    currentRun = 0;
                    if (!isToday) {
                        totalDaysMissed++;
                    }
                }
            }

            totalPages += dayPages;
            totalMinutes += dayMinutes;

            List<CalendarBookActivity> bookActivities = booksMap.values().stream()
                    .map(acc -> new CalendarBookActivity(acc.bookId, acc.title, acc.author, acc.pages, acc.seconds / 60))
                    .toList();

            daysList.add(new CalendarDayResponse(
                    date,
                    hasRead,
                    isToday,
                    isFuture,
                    dayPages,
                    dayMinutes,
                    booksMap.size(),
                    bookActivities
            ));
        }

        String monthStr = String.format("%04d-%02d", year, month);

        return new CalendarMonthResponse(
                monthStr,
                year,
                month,
                totalDaysRead,
                totalDaysMissed,
                totalPages,
                totalMinutes,
                bestStreakInMonth,
                daysList
        );
    }

    private static class CalendarBookActivityAccumulator {
        final String bookId;
        final String title;
        final String author;
        int pages = 0;
        int seconds = 0;

        CalendarBookActivityAccumulator(String bookId, String title, String author) {
            this.bookId = bookId;
            this.title = title;
            this.author = author;
        }
    }
}
