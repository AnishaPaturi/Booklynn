package com.readingsanctuary.api.notification;

import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.Collections;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.jdbc.core.simple.JdbcClient;

import com.readingsanctuary.api.analytics.dto.GoalProgressResponse;
import com.readingsanctuary.api.analytics.dto.StreakResponse;
import com.readingsanctuary.api.analytics.entity.ReadingGoal;
import com.readingsanctuary.api.analytics.enums.GoalPeriod;
import com.readingsanctuary.api.analytics.enums.GoalType;
import com.readingsanctuary.api.analytics.repository.ReadingActivitySessionRepository;
import com.readingsanctuary.api.analytics.repository.ReadingGoalRepository;
import com.readingsanctuary.api.analytics.service.ReadingGoalService;
import com.readingsanctuary.api.analytics.service.ReadingStreakService;
import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.enums.ReadingStatus;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.bookreview.repository.BookReviewRepository;
import com.readingsanctuary.api.notification.enums.NotificationCategory;
import com.readingsanctuary.api.notification.service.NotificationService;
import com.readingsanctuary.api.notification.service.NotificationTriggerService;
import com.readingsanctuary.api.user.repository.UserRepository;

@ExtendWith(MockitoExtension.class)
class NotificationTriggerServiceTest {

    @Mock private NotificationService notificationService;
    @Mock private UserRepository userRepository;
    @Mock private BookRepository bookRepository;
    @Mock private BookReviewRepository bookReviewRepository;
    @Mock private ReadingGoalRepository goalRepository;
    @Mock private ReadingGoalService goalService;
    @Mock private ReadingStreakService streakService;
    @Mock private ReadingActivitySessionRepository sessionRepository;
    @Mock private JdbcClient jdbcClient;

    private NotificationTriggerService triggerService;
    private final UUID userId = UUID.randomUUID();

    @BeforeEach
    void setUp() {
        triggerService = new NotificationTriggerService(
                notificationService, userRepository, bookRepository, bookReviewRepository,
                goalRepository, goalService, streakService, sessionRepository, jdbcClient);
    }

    @Test
    void onBookCompleted_publishesReviewAndMilestone() {
        Book book = mock(Book.class);
        UUID bookId = UUID.randomUUID();
        when(book.getId()).thenReturn(bookId);
        when(book.getTitle()).thenReturn("Iron Flame");
        when(bookRepository.countCompletedBooksBetween(userId, null, null)).thenReturn(10L);
        when(streakService.calculateStreaks(userId, ZoneOffset.UTC))
                .thenReturn(new StreakResponse(0, 0, null, null, List.of()));
        when(goalRepository.findAllByUser_IdAndIsActiveTrue(userId)).thenReturn(List.of());

        triggerService.onBookCompleted(userId, book);

        verify(notificationService).publish(
                eq(userId), eq(NotificationCategory.REVIEWS), eq("BOOK_FINISHED_REVIEW"),
                eq("review-finish:" + bookId), contains("finished a book"), anyString(),
                eq("/book/" + bookId), eq(bookId.toString()));
        verify(notificationService).publish(
                eq(userId), eq(NotificationCategory.MILESTONES), eq("BOOK_MILESTONE"),
                eq("milestone-books:10"), anyString(), contains("10th book"),
                eq("/statistics"), eq("10"));
    }

    @Test
    void evaluateMilestones_publishesWeeklyPagesStreakAndAnnualGoal() {
        when(sessionRepository.sumPagesAdvanced(eq(userId), any(), any())).thenReturn(120);
        when(streakService.calculateStreaks(userId, ZoneOffset.UTC))
                .thenReturn(new StreakResponse(7, 7, LocalDate.of(2026, 11, 29), LocalDate.of(2026, 12, 5), List.of()));
        ReadingGoal annual = mock(ReadingGoal.class);
        UUID goalId = UUID.randomUUID();
        when(annual.getId()).thenReturn(goalId);
        when(annual.getPeriodType()).thenReturn(GoalPeriod.YEARLY);
        when(goalRepository.findAllByUser_IdAndIsActiveTrue(userId)).thenReturn(List.of(annual));
        when(goalService.calculateProgress(userId, goalId))
                .thenReturn(new GoalProgressResponse(goalId, GoalType.BOOKS_COMPLETED, 12, 12, 100.0, 0, true));

        triggerService.evaluateMilestones(userId, ZoneOffset.UTC);

        verify(notificationService).publish(
                eq(userId), eq(NotificationCategory.MILESTONES), eq("WEEKLY_PAGES_MILESTONE"),
                anyString(), anyString(), contains("100 pages"), eq("/reading-activity/weekly"), anyString());
        verify(notificationService).publish(
                eq(userId), eq(NotificationCategory.MILESTONES), eq("STREAK_MILESTONE"),
                anyString(), anyString(), contains("7-day streak"), eq("/reading-activity"), eq("7"));
        verify(notificationService).publish(
                eq(userId), eq(NotificationCategory.MILESTONES), eq("ANNUAL_GOAL_REACHED"),
                eq("milestone-annual-goal:" + goalId), anyString(), contains("annual reading goal"),
                eq("/statistics/goals"), eq(goalId.toString()));
    }

    @Test
    void evaluateDailyReminderAndTbrAndMonthlyReport_coverAllRemainingCategories() {
        LocalDate today = LocalDate.of(2026, 12, 5);
        when(sessionRepository.findAllByUser_IdAndStartedAtBetweenOrderByStartedAtAsc(eq(userId), any(), any()))
                .thenReturn(Collections.emptyList());
        when(streakService.calculateStreaks(userId, ZoneOffset.UTC))
                .thenReturn(new StreakResponse(4, 4, LocalDate.of(2026, 12, 1), LocalDate.of(2026, 12, 4), List.of()));
        when(goalRepository.findAllByUser_IdAndIsActiveTrue(userId)).thenReturn(List.of());

        triggerService.evaluateDailyReadingReminder(userId, ZoneOffset.UTC, today);
        verify(notificationService).publish(
                eq(userId), eq(NotificationCategory.READING), eq("STREAK_RISK"),
                eq("daily-reminder:" + today), contains("streak"), anyString(), eq("/tracker/reading"), isNull());

        Book tbr = mock(Book.class);
        UUID tbrId = UUID.randomUUID();
        when(tbr.getId()).thenReturn(tbrId);
        when(tbr.getTitle()).thenReturn("Waiting Book");
        when(tbr.getReadingStatus()).thenReturn(ReadingStatus.TO_READ);
        when(tbr.getDeletedAt()).thenReturn(null);
        when(tbr.getCreatedAt()).thenReturn(OffsetDateTime.now().minusDays(35));
        when(bookRepository.findAllByCreatedBy_Id(userId)).thenReturn(List.of(tbr));

        triggerService.evaluateReviewsAndTbr(userId, ZoneOffset.UTC);
        verify(notificationService).publish(
                eq(userId), eq(NotificationCategory.TBR), eq("TBR_30_DAYS"),
                anyString(), anyString(), contains("30 days"), eq("/book/" + tbrId), eq(tbrId.toString()));

        when(bookRepository.countCompletedBooksBetween(eq(userId), any(), any())).thenReturn(5L);
        when(bookRepository.countCompletedBooksByGenre(eq(userId), any(), any()))
                .thenReturn(Collections.singletonList(new Object[]{"Dark Romance", 4L}));
        triggerService.evaluateMonthlyReport(userId, ZoneOffset.UTC, today);
        verify(notificationService).publish(
                eq(userId), eq(NotificationCategory.REPORTS), eq("MONTHLY_REPORT"),
                anyString(), contains("November"), contains("Dark Romance"), anyString(), anyString());

        triggerService.onBookUploaded(userId, tbrId, "Waiting Book");
        verify(notificationService).publish(
                eq(userId), eq(NotificationCategory.UPDATES), eq("UPLOAD_SUCCESS"),
                eq("upload:" + tbrId), anyString(), contains("Waiting Book"), eq("/book/" + tbrId), eq(tbrId.toString()), eq(true));
    }
}
