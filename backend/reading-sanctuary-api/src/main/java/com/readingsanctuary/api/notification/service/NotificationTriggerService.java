package com.readingsanctuary.api.notification.service;

import java.time.DayOfWeek;
import java.time.Instant;
import java.time.LocalDate;
import java.time.Month;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.ZonedDateTime;
import java.time.format.TextStyle;
import java.time.temporal.TemporalAdjusters;
import java.util.List;
import java.util.Locale;
import java.util.UUID;

import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.readingsanctuary.api.analytics.dto.GoalProgressResponse;
import com.readingsanctuary.api.analytics.dto.StreakResponse;
import com.readingsanctuary.api.analytics.entity.ReadingGoal;
import com.readingsanctuary.api.analytics.enums.GoalPeriod;
import com.readingsanctuary.api.analytics.repository.ReadingActivitySessionRepository;
import com.readingsanctuary.api.analytics.repository.ReadingGoalRepository;
import com.readingsanctuary.api.analytics.service.ReadingGoalService;
import com.readingsanctuary.api.analytics.service.ReadingStreakService;
import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.enums.ReadingStatus;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.bookreview.entity.BookReview;
import com.readingsanctuary.api.bookreview.repository.BookReviewRepository;
import com.readingsanctuary.api.notification.entity.NotificationPreference;
import com.readingsanctuary.api.notification.enums.NotificationCategory;
import com.readingsanctuary.api.user.entity.User;
import com.readingsanctuary.api.user.repository.UserRepository;

@Service
public class NotificationTriggerService {

    private static final List<Integer> BOOK_MILESTONES = List.of(1, 5, 10, 25, 50, 100);
    private static final List<Integer> STREAK_MILESTONES = List.of(7, 14, 30, 60, 100);
    private static final int WEEKLY_PAGE_MILESTONE = 100;

    private final NotificationService notificationService;
    private final UserRepository userRepository;
    private final BookRepository bookRepository;
    private final BookReviewRepository bookReviewRepository;
    private final ReadingGoalRepository goalRepository;
    private final ReadingGoalService goalService;
    private final ReadingStreakService streakService;
    private final ReadingActivitySessionRepository sessionRepository;
    private final JdbcClient jdbcClient;

    public NotificationTriggerService(
            NotificationService notificationService,
            UserRepository userRepository,
            BookRepository bookRepository,
            BookReviewRepository bookReviewRepository,
            ReadingGoalRepository goalRepository,
            ReadingGoalService goalService,
            ReadingStreakService streakService,
            ReadingActivitySessionRepository sessionRepository,
            JdbcClient jdbcClient) {
        this.notificationService = notificationService;
        this.userRepository = userRepository;
        this.bookRepository = bookRepository;
        this.bookReviewRepository = bookReviewRepository;
        this.goalRepository = goalRepository;
        this.goalService = goalService;
        this.streakService = streakService;
        this.sessionRepository = sessionRepository;
        this.jdbcClient = jdbcClient;
    }

    public void onBookUploaded(UUID userId, UUID bookId, String title) {
        String safeTitle = (title == null || title.isBlank()) ? "Your book" : title.trim();
        notificationService.publish(
                userId,
                NotificationCategory.UPDATES,
                "UPLOAD_SUCCESS",
                "upload:" + bookId,
                "Book upload successful",
                "\"" + safeTitle + "\" is ready in your library.",
                "/book/" + bookId,
                bookId.toString(),
                true
        );
    }

    public void onReadingSynced(UUID userId, int pages, int chapters, int sessions, ZoneId zone) {
        if (pages + chapters + sessions <= 0) return;
        ZoneId effectiveZone = zone != null ? zone : ZoneOffset.UTC;
        LocalDate today = LocalDate.now(effectiveZone);
        notificationService.publish(
                userId,
                NotificationCategory.UPDATES,
                "READING_SYNCED",
                "sync:" + today,
                "Reading data synced",
                "Your reading data has been synced across your account.",
                "/reading-activity",
                null,
                true
        );
        evaluateMilestones(userId, effectiveZone);
    }

    public void onBookCompleted(UUID userId, Book book) {
        if (book == null || book.getId() == null) return;
        String safeTitle = book.getTitle() == null || book.getTitle().isBlank() ? "your book" : book.getTitle();
        notificationService.publish(
                userId,
                NotificationCategory.REVIEWS,
                "BOOK_FINISHED_REVIEW",
                "review-finish:" + book.getId(),
                "You finished a book! How was it?",
                "Rate and review \"" + safeTitle + "\" while it's fresh.",
                "/book/" + book.getId(),
                book.getId().toString()
        );

        long completedCount = bookRepository.countCompletedBooksBetween(userId, null, null);
        for (int milestone : BOOK_MILESTONES) {
            if (completedCount == milestone) {
                notificationService.publish(
                        userId,
                        NotificationCategory.MILESTONES,
                        "BOOK_MILESTONE",
                        "milestone-books:" + milestone,
                        "Reading milestone unlocked!",
                        "You've completed your " + ordinal(milestone) + " book!",
                        "/statistics",
                        String.valueOf(milestone)
                );
                break;
            }
        }
        evaluateMilestones(userId, ZoneOffset.UTC);
    }

    @Transactional
    public void evaluateForUser(UUID userId) {
        NotificationPreference prefs = notificationService.getOrCreatePreferences(userId);
        ZoneId zone = safeZone(prefs.getTimezone());
        evaluateMilestones(userId, zone);
        evaluateReviewsAndTbr(userId, zone);
        evaluateMonthlyReport(userId, zone);
    }

    @Scheduled(cron = "0 0 * * * *")
    @Transactional
    public void runHourlyReminders() {
        Instant now = Instant.now();
        for (User user : userRepository.findAll()) {
            if (!user.isActive() || user.getId() == null) continue;
            UUID userId = user.getId();
            NotificationPreference prefs = notificationService.getOrCreatePreferences(userId);
            ZoneId zone = safeZone(prefs.getTimezone());
            ZonedDateTime localNow = now.atZone(zone);
            if (localNow.getHour() == prefs.getReminderHour()) {
                evaluateDailyReadingReminder(userId, zone, localNow.toLocalDate());
                evaluateReviewsAndTbr(userId, zone);
            }
            if (localNow.getDayOfMonth() <= 7 && localNow.getHour() == prefs.getReminderHour()) {
                evaluateMonthlyReport(userId, zone);
            }
            evaluateMilestones(userId, zone);
        }
    }

    public void evaluateDailyReadingReminder(UUID userId, ZoneId zone, LocalDate today) {
        if (hasReadToday(userId, zone, today)) {
            return;
        }
        StreakResponse streak = streakService.calculateStreaks(userId, zone);
        List<ReadingGoal> activeGoals = goalRepository.findAllByUser_IdAndIsActiveTrue(userId);
        boolean hasDailyGoal = activeGoals.stream().anyMatch(g -> g.getPeriodType() == GoalPeriod.DAILY);

        String title;
        String body;
        String kind;
        if (streak.currentStreak() >= 2 && !streak.isTodayComplete()) {
            kind = "STREAK_RISK";
            title = "Maintain your reading streak!";
            body = "You're on a " + streak.currentStreak() + "-day streak — read a few minutes today to keep it alive.";
        } else if (hasDailyGoal) {
            kind = "DAILY_GOAL_WAITING";
            title = "Your daily reading goal is waiting.";
            body = "You haven't read today. Open Booklynn to make progress toward your goal.";
        } else {
            kind = "DAILY_REMINDER";
            title = "Time to continue reading!";
            body = "You haven't read today — your current book is waiting for you.";
        }

        notificationService.publish(
                userId,
                NotificationCategory.READING,
                kind,
                "daily-reminder:" + today,
                title,
                body,
                "/tracker/reading",
                null
        );
    }

    public void evaluateMilestones(UUID userId, ZoneId zone) {
        LocalDate today = LocalDate.now(zone);

        // Weekly 100 pages milestone
        LocalDate weekStart = today.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY));
        long weeklyPages = countWeeklyPages(userId, zone, weekStart, today);
        if (weeklyPages >= WEEKLY_PAGE_MILESTONE) {
            notificationService.publish(
                    userId,
                    NotificationCategory.MILESTONES,
                    "WEEKLY_PAGES_MILESTONE",
                    "milestone-weekly-pages:" + weekStart,
                    "Weekly reading milestone!",
                    "You've read " + WEEKLY_PAGE_MILESTONE + " pages this week.",
                    "/reading-activity/weekly",
                    String.valueOf(weeklyPages)
            );
        }

        // Streak milestones (7, 14, 30, 60, 100 days)
        StreakResponse streak = streakService.calculateStreaks(userId, zone);
        int currentStreak = streak.currentStreak();
        for (int target : STREAK_MILESTONES) {
            if (currentStreak >= target) {
                notificationService.publish(
                        userId,
                        NotificationCategory.MILESTONES,
                        "STREAK_MILESTONE",
                        "milestone-streak:" + target + ":" + streak.streakStartDate(),
                        "Reading streak milestone!",
                        "You've maintained a " + target + "-day streak.",
                        "/reading-activity",
                        String.valueOf(target)
                );
            }
        }

        // Annual reading goal reached
        for (ReadingGoal goal : goalRepository.findAllByUser_IdAndIsActiveTrue(userId)) {
            if (goal.getPeriodType() != GoalPeriod.YEARLY) continue;
            GoalProgressResponse progress = goalService.calculateProgress(userId, goal.getId());
            if (progress.completed()) {
                notificationService.publish(
                        userId,
                        NotificationCategory.MILESTONES,
                        "ANNUAL_GOAL_REACHED",
                        "milestone-annual-goal:" + goal.getId(),
                        "Annual reading goal reached!",
                        "You've reached your annual reading goal!",
                        "/statistics/goals",
                        goal.getId().toString()
                );
            }
        }
    }

    public void evaluateReviewsAndTbr(UUID userId, ZoneId zone) {
        LocalDate today = LocalDate.now(zone);
        List<Book> allBooks = bookRepository.findAllByCreatedBy_Id(userId).stream()
                .filter(b -> b.getDeletedAt() == null)
                .toList();

        // Review reminders for recently completed books
        LocalDate recentCutoff = today.minusDays(14);
        for (Book book : allBooks) {
            if (book.getReadingStatus() != ReadingStatus.COMPLETED || book.getCompletedAt() == null) continue;
            if (book.getCompletedAt().isBefore(recentCutoff)) continue;
            BookReview review = bookReviewRepository.findByBook_Id(book.getId()).orElse(null);
            boolean hasRating = book.getRating() != null || (review != null && review.getRating() != null);
            boolean hasWrittenReview = review != null && review.getReview() != null && !review.getReview().isBlank();
            if (!hasRating) {
                notificationService.publish(
                        userId,
                        NotificationCategory.REVIEWS,
                        "RATE_LATEST_READ",
                        "review-rate:" + book.getId(),
                        "Don't forget to rate your latest read.",
                        "\"" + book.getTitle() + "\" is waiting for your rating.",
                        "/book/" + book.getId(),
                        book.getId().toString()
                );
                break;
            } else if (!hasWrittenReview) {
                notificationService.publish(
                        userId,
                        NotificationCategory.REVIEWS,
                        "INCOMPLETE_REVIEW",
                        "review-incomplete:" + book.getId(),
                        "Your book review is still incomplete.",
                        "Add a few thoughts on \"" + book.getTitle() + "\" to wrap up your review.",
                        "/book/" + book.getId(),
                        book.getId().toString()
                );
                break;
            }
        }

        // TBR reminders
        List<Book> tbrBooks = allBooks.stream()
                .filter(b -> b.getReadingStatus() == ReadingStatus.TO_READ)
                .toList();
        boolean hasCurrentlyReading = allBooks.stream()
                .anyMatch(b -> b.getReadingStatus() == ReadingStatus.CURRENTLY_READING);

        if (!tbrBooks.isEmpty()) {
            OffsetDateTime thirtyDaysAgo = OffsetDateTime.now().minusDays(30);
            Book sitting = tbrBooks.stream()
                    .filter(b -> b.getCreatedAt() != null && b.getCreatedAt().isBefore(thirtyDaysAgo))
                    .findFirst()
                    .orElse(null);
            String monthBucket = today.getYear() + "-" + today.getMonthValue();
            if (sitting != null) {
                notificationService.publish(
                        userId,
                        NotificationCategory.TBR,
                        "TBR_30_DAYS",
                        "tbr-30:" + sitting.getId() + ":" + monthBucket,
                        "TBR book waiting",
                        "\"" + sitting.getTitle() + "\" has been sitting on your TBR for 30 days.",
                        "/book/" + sitting.getId(),
                        sitting.getId().toString()
                );
            } else if (!hasCurrentlyReading) {
                notificationService.publish(
                        userId,
                        NotificationCategory.TBR,
                        "PICK_NEXT_BOOK",
                        "tbr-pick:" + today.withDayOfMonth(1),
                        "It's time to pick your next book.",
                        "You have " + tbrBooks.size() + " books waiting on your TBR shelf.",
                        "/tracker/tbr",
                        null
                );
            } else if (tbrBooks.size() >= 10) {
                notificationService.publish(
                        userId,
                        NotificationCategory.TBR,
                        "TBR_GROWING",
                        "tbr-growing:" + monthBucket,
                        "Your TBR shelf is growing!",
                        "You now have " + tbrBooks.size() + " books on your Want to Read shelf.",
                        "/tracker/tbr",
                        null
                );
            }
        }
    }

    public void evaluateMonthlyReport(UUID userId, ZoneId zone) {
        evaluateMonthlyReport(userId, zone, LocalDate.now(zone));
    }

    public void evaluateMonthlyReport(UUID userId, ZoneId zone, LocalDate today) {
        if (today.getDayOfMonth() > 7) return;
        LocalDate prevMonthStart = today.minusMonths(1).withDayOfMonth(1);
        LocalDate prevMonthEnd = prevMonthStart.withDayOfMonth(prevMonthStart.lengthOfMonth());

        long count = bookRepository.countCompletedBooksBetween(userId, prevMonthStart, prevMonthEnd);
        if (count <= 0) return;

        List<Object[]> genres = bookRepository.countCompletedBooksByGenre(userId, prevMonthStart, prevMonthEnd);
        String monthName = Month.of(prevMonthStart.getMonthValue()).getDisplayName(TextStyle.FULL, Locale.ENGLISH);
        StringBuilder body = new StringBuilder("You read ").append(count)
                .append(count == 1 ? " book" : " books").append(" in ").append(monthName).append(".");
        if (!genres.isEmpty() && genres.getFirst()[0] != null) {
            body.append(" Your most-read genre was ").append(genres.getFirst()[0]).append(".");
        }

        notificationService.publish(
                userId,
                NotificationCategory.REPORTS,
                "MONTHLY_REPORT",
                "monthly-report:" + prevMonthStart.getYear() + "-" + prevMonthStart.getMonthValue(),
                "Your " + monthName + " reading report is ready!",
                body.toString(),
                "/statistics/wrap-up?year=" + prevMonthStart.getYear(),
                prevMonthStart.toString()
        );
    }

    public void publishProductAnnouncement(UUID userId, String releaseKey, String title, String body) {
        notificationService.publish(
                userId,
                NotificationCategory.UPDATES,
                "NEW_FEATURES",
                "feature:" + releaseKey,
                title,
                body,
                "/settings",
                releaseKey
        );
    }

    private boolean hasReadToday(UUID userId, ZoneId zone, LocalDate today) {
        OffsetDateTime start = today.atStartOfDay(zone).toOffsetDateTime();
        OffsetDateTime end = today.plusDays(1).atStartOfDay(zone).toOffsetDateTime();
        if (!sessionRepository.findAllByUser_IdAndStartedAtBetweenOrderByStartedAtAsc(userId, start, end).isEmpty()) {
            return true;
        }
        if (jdbcClient != null) {
            try {
                var spec = jdbcClient.sql("""
                        SELECT COALESCE(SUM(pages_read + epub_locations + chapters_listened + reading_seconds + listening_seconds), 0)
                        FROM daily_activity_summary
                        WHERE user_id = :user AND activity_date = :today
                        """);
                if (spec != null) {
                    Long total = spec.param("user", userId)
                            .param("today", today)
                            .query(Long.class)
                            .single();
                    return total != null && total > 0;
                }
            } catch (DataAccessException ignored) {
            }
        }
        return false;
    }

    private long countWeeklyPages(UUID userId, ZoneId zone, LocalDate weekStart, LocalDate today) {
        OffsetDateTime start = weekStart.atStartOfDay(zone).toOffsetDateTime();
        OffsetDateTime end = today.plusDays(1).atStartOfDay(zone).toOffsetDateTime();
        long sessionPages = sessionRepository.sumPagesAdvanced(userId, start, end);
        long trackedPages = 0;
        if (jdbcClient != null) {
            try {
                var spec = jdbcClient.sql("""
                        SELECT COALESCE(SUM(pages_read), 0)
                        FROM daily_activity_summary
                        WHERE user_id = :user AND activity_date >= :start AND activity_date <= :end
                        """);
                if (spec != null) {
                    Long v = spec.param("user", userId)
                            .param("start", weekStart)
                            .param("end", today)
                            .query(Long.class)
                            .single();
                    if (v != null) trackedPages = v;
                }
            } catch (DataAccessException ignored) {
            }
        }
        return Math.max(sessionPages, trackedPages);
    }

    private static ZoneId safeZone(String timezone) {
        if (timezone == null || timezone.isBlank()) return ZoneOffset.UTC;
        try {
            return ZoneId.of(timezone.trim());
        } catch (Exception ex) {
            return ZoneOffset.UTC;
        }
    }

    private static String ordinal(int value) {
        int mod100 = value % 100;
        if (mod100 >= 11 && mod100 <= 13) return value + "th";
        return switch (value % 10) {
            case 1 -> value + "st";
            case 2 -> value + "nd";
            case 3 -> value + "rd";
            default -> value + "th";
        };
    }
}
