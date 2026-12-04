package com.readingsanctuary.api.analytics.dto;

public record YearlyWrapUpResponse(
        int year,
        long totalCompletedBooks,
        long totalReadingMinutes,
        long totalAudiobookMinutes,
        long totalTtsMinutes,
        long totalPagesAdvanced,
        String mostReadGenre,
        String mostReadAuthor,
        int longestStreak,
        String mostActiveMonth,
        double averageBooksPerMonth,
        Integer month,
        int activeReadingDays,
        String biggestReadingDay,
        long biggestDayMinutes,
        String mostReadBook,
        java.util.List<CompletedBook> readingTimeline,
        java.util.List<MonthlyActivity> monthlyActivity
) {
    public record CompletedBook(String title, java.time.LocalDate date) {}
    public record MonthlyActivity(int month, long minutes) {}
}
