package com.readingsanctuary.api.notification.dto;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

import com.readingsanctuary.api.notification.enums.NotificationCategory;

import jakarta.validation.constraints.*;

public final class NotificationDtos {
    private NotificationDtos() {}

    public record NotificationResponse(
            UUID id,
            NotificationCategory category,
            String kind,
            String title,
            String body,
            String actionRoute,
            String referenceId,
            boolean read,
            OffsetDateTime readAt,
            OffsetDateTime createdAt
    ) {}

    public record NotificationListResponse(
            long unreadCount,
            List<NotificationResponse> items
    ) {}

    public record NotificationPreferenceResponse(
            boolean dailyReadingReminders,
            boolean readingMilestones,
            boolean reviewReminders,
            boolean tbrReminders,
            boolean monthlyReports,
            boolean productUpdates,
            int reminderHour,
            int reminderMinute,
            String timezone
    ) {}

    public record NotificationPreferenceRequest(
            Boolean dailyReadingReminders,
            Boolean readingMilestones,
            Boolean reviewReminders,
            Boolean tbrReminders,
            Boolean monthlyReports,
            Boolean productUpdates,
            @Min(0) @Max(23) Integer reminderHour,
            @Min(0) @Max(59) Integer reminderMinute,
            @Size(max = 64) String timezone
    ) {}

    public record RegisterDeviceRequest(
            @NotBlank @Size(max = 512) String fcmToken,
            @NotBlank @Size(max = 32) String platform,
            @Size(max = 150) String deviceName,
            @Size(max = 150) String deviceFingerprint
    ) {}

    public record UnregisterDeviceRequest(
            @NotBlank @Size(max = 512) String fcmToken
    ) {}

    public record DeviceRegistrationResponse(
            UUID id,
            String platform,
            String deviceName,
            boolean active
    ) {}
}
