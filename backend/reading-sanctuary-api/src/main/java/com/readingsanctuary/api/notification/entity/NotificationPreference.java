package com.readingsanctuary.api.notification.entity;

import java.time.OffsetDateTime;
import java.util.UUID;

import com.readingsanctuary.api.notification.enums.NotificationCategory;

import jakarta.persistence.*;

@Entity
@Table(name = "notification_preferences")
public class NotificationPreference {

    @Id
    @Column(name = "user_id")
    private UUID userId;

    @Column(name = "daily_reading_reminders", nullable = false)
    private boolean dailyReadingReminders = true;

    @Column(name = "reading_milestones", nullable = false)
    private boolean readingMilestones = true;

    @Column(name = "review_reminders", nullable = false)
    private boolean reviewReminders = true;

    @Column(name = "tbr_reminders", nullable = false)
    private boolean tbrReminders = false;

    @Column(name = "monthly_reports", nullable = false)
    private boolean monthlyReports = true;

    @Column(name = "product_updates", nullable = false)
    private boolean productUpdates = false;

    @Column(name = "reminder_hour", nullable = false)
    private int reminderHour = 20;

    @Column(name = "reminder_minute", nullable = false)
    private int reminderMinute = 0;

    @Column(nullable = false, length = 64)
    private String timezone = "UTC";

    @Column(name = "updated_at", nullable = false)
    private OffsetDateTime updatedAt;

    @PrePersist
    @PreUpdate
    protected void touch() {
        updatedAt = OffsetDateTime.now();
    }

    public boolean isCategoryEnabled(NotificationCategory category) {
        return switch (category) {
            case READING -> dailyReadingReminders;
            case MILESTONES -> readingMilestones;
            case REVIEWS -> reviewReminders;
            case TBR -> tbrReminders;
            case REPORTS -> monthlyReports;
            case UPDATES -> productUpdates;
        };
    }

    public UUID getUserId() { return userId; }
    public void setUserId(UUID userId) { this.userId = userId; }
    public boolean isDailyReadingReminders() { return dailyReadingReminders; }
    public void setDailyReadingReminders(boolean dailyReadingReminders) { this.dailyReadingReminders = dailyReadingReminders; }
    public boolean isReadingMilestones() { return readingMilestones; }
    public void setReadingMilestones(boolean readingMilestones) { this.readingMilestones = readingMilestones; }
    public boolean isReviewReminders() { return reviewReminders; }
    public void setReviewReminders(boolean reviewReminders) { this.reviewReminders = reviewReminders; }
    public boolean isTbrReminders() { return tbrReminders; }
    public void setTbrReminders(boolean tbrReminders) { this.tbrReminders = tbrReminders; }
    public boolean isMonthlyReports() { return monthlyReports; }
    public void setMonthlyReports(boolean monthlyReports) { this.monthlyReports = monthlyReports; }
    public boolean isProductUpdates() { return productUpdates; }
    public void setProductUpdates(boolean productUpdates) { this.productUpdates = productUpdates; }
    public int getReminderHour() { return reminderHour; }
    public void setReminderHour(int reminderHour) { this.reminderHour = reminderHour; }
    public int getReminderMinute() { return reminderMinute; }
    public void setReminderMinute(int reminderMinute) { this.reminderMinute = reminderMinute; }
    public String getTimezone() { return timezone; }
    public void setTimezone(String timezone) { this.timezone = timezone; }
    public OffsetDateTime getUpdatedAt() { return updatedAt; }
    public void setUpdatedAt(OffsetDateTime updatedAt) { this.updatedAt = updatedAt; }
}
