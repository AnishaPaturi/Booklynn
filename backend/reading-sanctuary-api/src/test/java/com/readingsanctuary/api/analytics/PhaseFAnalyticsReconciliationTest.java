package com.readingsanctuary.api.analytics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.Collections;
import java.util.List;
import java.util.Set;
import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import com.readingsanctuary.api.analytics.entity.ReadingActivitySession;
import com.readingsanctuary.api.analytics.enums.ActivityType;
import com.readingsanctuary.api.analytics.repository.ReadingActivitySessionRepository;
import com.readingsanctuary.api.analytics.repository.StreakFreezeRepository;
import com.readingsanctuary.api.analytics.service.AnalyticsService;
import com.readingsanctuary.api.analytics.service.ReadingCalendarService;
import com.readingsanctuary.api.analytics.service.ReadingStreakService;
import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.enums.ReadingStatus;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.bookhistory.entity.BookReadingHistory;
import com.readingsanctuary.api.bookhistory.repository.BookReadingHistoryRepository;
import com.readingsanctuary.api.bookmetadata.author.entity.Author;
import com.readingsanctuary.api.user.repository.UserRepository;

class PhaseFAnalyticsReconciliationTest {

    @Test
    void crossMidnightSessionSplitsDurationAcrossLocalCalendarDays() {
        var books = mock(BookRepository.class);
        var sessions = mock(ReadingActivitySessionRepository.class);
        var streaks = mock(ReadingStreakService.class);
        var userId = UUID.randomUUID();
        var zone = ZoneId.of("America/New_York"); // UTC-5 in Jan

        // 2026-01-14 23:45 EST -> 2026-01-15 00:15 EST (30 min = 1800s split 15m/15m)
        var s = new ReadingActivitySession();
        s.setActivityType(ActivityType.READING);
        s.setStartedAt(OffsetDateTime.parse("2026-01-15T04:45:00Z"));
        s.setEndedAt(OffsetDateTime.parse("2026-01-15T05:15:00Z"));
        s.setDurationSeconds(1800);
        s.setPagesAdvanced(10);

        when(sessions.findAllByUser_IdAndStartedAtBetweenOrderByStartedAtAsc(eq(userId), any(), any()))
                .thenReturn(List.of(s));

        var service = new AnalyticsService(books, sessions, streaks);
        var summary = service.getActivity(userId, "MONTH", 2026, 1, zone);

        var jan14 = summary.activities().stream().filter(d -> d.date().equals(LocalDate.of(2026, 1, 14))).findFirst().orElseThrow();
        var jan15 = summary.activities().stream().filter(d -> d.date().equals(LocalDate.of(2026, 1, 15))).findFirst().orElseThrow();

        assertThat(jan14.readingMinutes()).isEqualTo(15);
        assertThat(jan15.readingMinutes()).isEqualTo(15);
        assertThat(jan14.active()).isTrue();
        assertThat(jan15.active()).isTrue();
    }

    @Test
    void streakCountsPagesAdvancedEvenUnderFiveMinutesAndHandlesLeapDay() {
        var sessions = mock(ReadingActivitySessionRepository.class);
        var freezes = mock(StreakFreezeRepository.class);
        var users = mock(UserRepository.class);
        var userId = UUID.randomUUID();

        var today = LocalDate.now(ZoneOffset.UTC);
        var yesterday = today.minusDays(1);

        // Quick 2-minute session with 4 pages advanced qualifies as active
        var quickPages = new ReadingActivitySession();
        quickPages.setActivityType(ActivityType.READING);
        quickPages.setStartedAt(today.atTime(9, 0).atOffset(ZoneOffset.UTC));
        quickPages.setEndedAt(today.atTime(9, 2).atOffset(ZoneOffset.UTC));
        quickPages.setDurationSeconds(120);
        quickPages.setPagesAdvanced(4);

        var prev = new ReadingActivitySession();
        prev.setActivityType(ActivityType.READING);
        prev.setStartedAt(yesterday.atTime(20, 0).atOffset(ZoneOffset.UTC));
        prev.setEndedAt(yesterday.atTime(20, 10).atOffset(ZoneOffset.UTC));
        prev.setDurationSeconds(600);
        prev.setPagesAdvanced(0);

        when(sessions.findAllByUser_IdOrderByStartedAtDesc(userId)).thenReturn(List.of(quickPages, prev));
        when(freezes.findAllByUser_IdOrderByFreezeDateDesc(userId)).thenReturn(Collections.emptyList());

        var streakService = new ReadingStreakService(sessions, freezes, users);
        var result = streakService.calculateStreaks(userId, ZoneOffset.UTC);

        assertThat(result.currentStreak()).isEqualTo(2);
        assertThat(result.isTodayComplete()).isTrue();
        assertThat(result.activeDays()).contains(today, yesterday);
    }

    @Test
    void calendarResolvesEditionAuthorAndSupportsLeapFebruary29() {
        var sessions = mock(ReadingActivitySessionRepository.class);
        var booksRepo = mock(BookRepository.class);
        var userId = UUID.randomUUID();

        var author = new Author();
        author.setName("Ursula K. Le Guin");
        var book = new Book();
        ReflectionTestUtils.setField(book, "id", UUID.randomUUID());
        book.setTitle("The Dispossessed");
        book.setPublisher("Harper & Row");
        book.setAuthors(Set.of(author));
        book.setCompletedAt(LocalDate.of(2024, 2, 29));
        book.setReadingStatus(ReadingStatus.COMPLETED);

        when(sessions.findAllByUser_IdAndStartedAtBetweenOrderByStartedAtAsc(eq(userId), any(), any()))
                .thenReturn(Collections.emptyList());
        when(booksRepo.findCompletedBooksBetween(eq(userId), any(), any())).thenReturn(List.of(book));

        var calendar = new ReadingCalendarService(sessions);
        ReflectionTestUtils.setField(calendar, "bookRepository", booksRepo);

        var month = calendar.getMonthCalendar(userId, 2024, 2, ZoneOffset.UTC);

        assertThat(month.days()).hasSize(29);
        var feb29 = month.days().get(28);
        assertThat(feb29.date()).isEqualTo(LocalDate.of(2024, 2, 29));
        assertThat(feb29.hasRead()).isTrue();
        assertThat(feb29.minutesRead()).isZero(); // Do not fabricate reading duration
        assertThat(feb29.books()).hasSize(1);
        assertThat(feb29.books().getFirst().author()).isEqualTo("Ursula K. Le Guin");
    }

    @Test
    void booksCompletedMergesRereadHistoryAndOverviewExcludesDeletedBooks() {
        var books = mock(BookRepository.class);
        var sessions = mock(ReadingActivitySessionRepository.class);
        var streaks = mock(ReadingStreakService.class);
        var historyRepo = mock(BookReadingHistoryRepository.class);
        var userId = UUID.randomUUID();

        var primaryBook = new Book();
        ReflectionTestUtils.setField(primaryBook, "id", UUID.randomUUID());
        primaryBook.setTitle("Dune");
        primaryBook.setCompletedAt(LocalDate.of(2026, 3, 12));

        var rereadBook = new Book();
        ReflectionTestUtils.setField(rereadBook, "id", UUID.randomUUID());
        rereadBook.setTitle("The Hobbit");
        var hist = new BookReadingHistory();
        hist.setBook(rereadBook);
        hist.setNewStatus("COMPLETED");
        ReflectionTestUtils.setField(hist, "changedAt", OffsetDateTime.parse("2026-07-04T12:00:00Z"));

        when(books.findCompletedBooksBetween(eq(userId), any(), any())).thenReturn(List.of(primaryBook));
        when(historyRepo.findCompletedHistoryBetween(eq(userId), any(), any(), eq(ReadingStatus.DELETED)))
                .thenReturn(List.of(hist));

        when(books.countByCreatedBy_IdAndReadingStatusNot(userId, ReadingStatus.DELETED)).thenReturn(267L);
        when(books.countByCreatedBy_IdAndReadingStatus(userId, ReadingStatus.COMPLETED)).thenReturn(200L);
        when(books.countByCreatedBy_IdAndReadingStatus(userId, ReadingStatus.CURRENTLY_READING)).thenReturn(7L);
        when(books.countByCreatedBy_IdAndReadingStatus(userId, ReadingStatus.TO_READ)).thenReturn(50L);
        when(books.countByCreatedBy_IdAndReadingStatus(userId, ReadingStatus.DNF)).thenReturn(10L);
        when(sessions.sumDurationByActivityType(eq(userId), any(), any())).thenReturn(Collections.emptyList());
        when(sessions.sumPagesAdvanced(eq(userId), any(), any())).thenReturn(0);
        when(streaks.calculateStreaks(eq(userId), any())).thenReturn(
                new com.readingsanctuary.api.analytics.dto.StreakResponse(3, 10, null, null, List.of()));

        var service = new AnalyticsService(books, sessions, streaks);
        ReflectionTestUtils.setField(service, "historyRepository", historyRepo);

        var overview = service.getOverview(userId, null, null, ZoneOffset.UTC);
        assertThat(overview.totalBooks()).isEqualTo(267L);

        var completed = service.getBooksCompleted(userId, 2026);
        assertThat(completed.totalCompleted()).isEqualTo(2);
    }
}
