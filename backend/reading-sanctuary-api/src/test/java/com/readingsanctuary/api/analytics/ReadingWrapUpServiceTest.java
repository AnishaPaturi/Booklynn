package com.readingsanctuary.api.analytics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.util.List;
import java.util.UUID;

import com.readingsanctuary.api.analytics.entity.ReadingActivitySession;
import com.readingsanctuary.api.analytics.enums.ActivityType;
import com.readingsanctuary.api.analytics.repository.ReadingActivitySessionRepository;
import com.readingsanctuary.api.analytics.service.ReadingWrapUpService;
import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.repository.BookRepository;
import org.junit.jupiter.api.Test;

class ReadingWrapUpServiceTest {
    @Test
    void monthlyReportUsesLocalDaysAndRecordedSessions() {
        var books = mock(BookRepository.class);
        var sessions = mock(ReadingActivitySessionRepository.class);
        var account = UUID.randomUUID();
        var book = new Book();
        book.setTitle("A finished book");
        book.setCompletedAt(LocalDate.of(2026, 12, 3));
        when(books.findCompletedBooksBetween(account, LocalDate.of(2026, 12, 1),
                LocalDate.of(2026, 12, 31))).thenReturn(List.of(book));
        var reading = new ReadingActivitySession();
        reading.setStartedAt(OffsetDateTime.parse("2026-11-30T20:00:00Z"));
        reading.setActivityType(ActivityType.READING);
        reading.setDurationSeconds(180);
        reading.setPagesAdvanced(8);
        reading.setBook(book);
        var listening = new ReadingActivitySession();
        listening.setStartedAt(OffsetDateTime.parse("2026-12-02T05:00:00Z"));
        listening.setActivityType(ActivityType.AUDIOBOOK);
        listening.setDurationSeconds(300);
        when(sessions.findAllByUser_IdAndStartedAtBetweenOrderByStartedAtAsc(account,
                OffsetDateTime.parse("2026-12-01T00:00:00+05:30"),
                OffsetDateTime.parse("2026-12-31T23:59:59.999999999+05:30")))
                .thenReturn(List.of(reading, listening));

        var report = new ReadingWrapUpService(books, sessions)
                .generateWrapUp(account, 2026, 12, ZoneId.of("Asia/Kolkata"));

        assertThat(report.totalReadingMinutes()).isEqualTo(3);
        assertThat(report.totalAudiobookMinutes()).isEqualTo(5);
        assertThat(report.totalPagesAdvanced()).isEqualTo(8);
        assertThat(report.totalCompletedBooks()).isEqualTo(1);
        assertThat(report.longestStreak()).isEqualTo(2);
        assertThat(report.biggestReadingDay()).isEqualTo("2026-12-02");
        assertThat(report.mostReadBook()).isEqualTo(book.getTitle());
        assertThat(report.readingTimeline()).hasSize(1);
    }
}
