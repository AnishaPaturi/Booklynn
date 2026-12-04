package com.readingsanctuary.api.analytics.service;

import java.time.LocalDate;
import java.time.Month;
import java.time.ZoneOffset;
import java.time.format.TextStyle;
import java.util.*;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.readingsanctuary.api.analytics.dto.YearlyWrapUpResponse;
import com.readingsanctuary.api.analytics.enums.ActivityType;
import com.readingsanctuary.api.analytics.repository.ReadingActivitySessionRepository;
import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.repository.BookRepository;

@Service
@Transactional(readOnly = true)
public class ReadingWrapUpService {

    private final BookRepository bookRepository;
    private final ReadingActivitySessionRepository sessionRepository;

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
        var seconds = new EnumMap<ActivityType, Long>(ActivityType.class);
        var daily = new TreeMap<LocalDate, Long>();
        var monthly = new TreeMap<Integer, Long>();
        var byBook = new TreeMap<String, Long>();
        long pages = 0;
        for (var session : sessions) {
            long duration = Math.max(0, session.getDurationSeconds());
            if (session.getActivityType() == ActivityType.READING) {
                pages += Math.max(0, session.getPagesAdvanced());
            }
            if (duration == 0) continue;
            var day = session.getStartedAt().atZoneSameInstant(zone).toLocalDate();
            seconds.merge(session.getActivityType(), duration, Long::sum);
            daily.merge(day, duration, Long::sum);
            monthly.merge(day.getMonthValue(), duration, Long::sum);
            if (session.getBook() != null && session.getActivityType() == ActivityType.READING) {
                byBook.merge(session.getBook().getTitle(), duration, Long::sum);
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
        var timeline = bookRepository.findCompletedBooksBetween(userId, start, end).stream()
                .filter(book -> book.getCompletedAt() != null)
                .sorted(Comparator.comparing(Book::getCompletedAt).thenComparing(Book::getTitle))
                .map(book -> new YearlyWrapUpResponse.CompletedBook(book.getTitle(), book.getCompletedAt()))
                .toList();
        var genres = bookRepository.countCompletedBooksByGenre(userId, start, end);
        var authors = bookRepository.countCompletedBooksByAuthor(userId, start, end);
        return new YearlyWrapUpResponse(
                year, timeline.size(),
                seconds.getOrDefault(ActivityType.READING, 0L) / 60,
                seconds.getOrDefault(ActivityType.AUDIOBOOK, 0L) / 60,
                seconds.getOrDefault(ActivityType.TTS, 0L) / 60,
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
