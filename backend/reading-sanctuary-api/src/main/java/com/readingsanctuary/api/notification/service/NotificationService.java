package com.readingsanctuary.api.notification.service;

import java.time.DateTimeException;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.util.List;
import java.util.Locale;
import java.util.Optional;
import java.util.UUID;

import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.notification.dto.NotificationDtos.*;
import com.readingsanctuary.api.notification.entity.AppNotification;
import com.readingsanctuary.api.notification.entity.NotificationPreference;
import com.readingsanctuary.api.notification.entity.UserDevice;
import com.readingsanctuary.api.notification.enums.NotificationCategory;
import com.readingsanctuary.api.notification.repository.AppNotificationRepository;
import com.readingsanctuary.api.notification.repository.NotificationPreferenceRepository;
import com.readingsanctuary.api.notification.repository.UserDeviceRepository;
import com.readingsanctuary.api.user.entity.User;
import com.readingsanctuary.api.user.repository.UserRepository;

@Service
public class NotificationService {

    private static final List<NotificationCategory> READING_FILTER_CATEGORIES = List.of(
            NotificationCategory.READING,
            NotificationCategory.REVIEWS,
            NotificationCategory.TBR,
            NotificationCategory.REPORTS
    );

    private final AppNotificationRepository notificationRepository;
    private final NotificationPreferenceRepository preferenceRepository;
    private final UserDeviceRepository deviceRepository;
    private final UserRepository userRepository;
    private final FcmPushService fcmPushService;
    private final org.springframework.jdbc.core.JdbcTemplate jdbc;

    public NotificationService(
            AppNotificationRepository notificationRepository,
            NotificationPreferenceRepository preferenceRepository,
            UserDeviceRepository deviceRepository,
            UserRepository userRepository,
            FcmPushService fcmPushService,
            org.springframework.jdbc.core.JdbcTemplate jdbc) {
        this.jdbc = jdbc;
        this.notificationRepository = notificationRepository;
        this.preferenceRepository = preferenceRepository;
        this.deviceRepository = deviceRepository;
        this.userRepository = userRepository;
        this.fcmPushService = fcmPushService;
    }

    @Transactional
    public NotificationListResponse listNotifications(UUID userId, String filter) {
        requireUser(userId);
        String normalized = filter == null ? "ALL" : filter.trim().toUpperCase(Locale.ROOT);
        List<AppNotification> items = switch (normalized) {
            case "UNREAD" -> notificationRepository.findTop100ByUser_IdAndReadFalseOrderByCreatedAtDesc(userId);
            case "READING" -> notificationRepository.findTop100ByUser_IdAndCategoryInOrderByCreatedAtDesc(
                    userId, READING_FILTER_CATEGORIES);
            case "MILESTONES" -> notificationRepository.findTop100ByUser_IdAndCategoryInOrderByCreatedAtDesc(
                    userId, List.of(NotificationCategory.MILESTONES));
            case "UPDATES" -> notificationRepository.findTop100ByUser_IdAndCategoryInOrderByCreatedAtDesc(
                    userId, List.of(NotificationCategory.UPDATES));
            default -> notificationRepository.findTop100ByUser_IdOrderByCreatedAtDesc(userId);
        };
        long unreadCount = notificationRepository.countByUser_IdAndReadFalse(userId);
        return new NotificationListResponse(unreadCount, items.stream().map(this::toDto).toList());
    }

    @Transactional
    public NotificationResponse markRead(UUID userId, UUID notificationId) {
        AppNotification notification = notificationRepository.findByIdAndUser_Id(notificationId, userId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Notification not found"));
        if (!notification.isRead()) {
            notification.setRead(true);
            notification.setReadAt(OffsetDateTime.now());
            notification = notificationRepository.save(notification);
        }
        return toDto(notification);
    }

    @Transactional
    public int markAllRead(UUID userId) {
        requireUser(userId);
        return notificationRepository.markAllRead(userId, OffsetDateTime.now());
    }

    @Transactional
    public NotificationPreference getOrCreatePreferences(UUID userId) {
        requireUser(userId);
        return preferenceRepository.findById(userId).orElseGet(() -> {
            NotificationPreference pref = new NotificationPreference();
            pref.setUserId(userId);
            return preferenceRepository.save(pref);
        });
    }

    @Transactional
    public NotificationPreferenceResponse getPreferences(UUID userId) {
        return toPreferenceDto(getOrCreatePreferences(userId));
    }

    @Transactional
    public NotificationPreferenceResponse updatePreferences(UUID userId, NotificationPreferenceRequest request) {
        NotificationPreference pref = getOrCreatePreferences(userId);
        if (request.dailyReadingReminders() != null) pref.setDailyReadingReminders(request.dailyReadingReminders());
        if (request.readingMilestones() != null) pref.setReadingMilestones(request.readingMilestones());
        if (request.reviewReminders() != null) pref.setReviewReminders(request.reviewReminders());
        if (request.tbrReminders() != null) pref.setTbrReminders(request.tbrReminders());
        if (request.monthlyReports() != null) pref.setMonthlyReports(request.monthlyReports());
        if (request.productUpdates() != null) pref.setProductUpdates(request.productUpdates());
        if (request.reminderHour() != null) pref.setReminderHour(request.reminderHour());
        if (request.reminderMinute() != null) pref.setReminderMinute(request.reminderMinute());
        if (request.timezone() != null && !request.timezone().isBlank()) {
            String tz = request.timezone().trim();
            try {
                ZoneId.of(tz);
            } catch (DateTimeException ex) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid timezone");
            }
            pref.setTimezone(tz);
        }
        return toPreferenceDto(preferenceRepository.save(pref));
    }

    @Transactional
    public DeviceRegistrationResponse registerDevice(UUID userId, RegisterDeviceRequest request) {
        User user = requireUser(userId);
        String token = request.fcmToken().trim();
        String platform = request.platform().trim().toUpperCase(Locale.ROOT);
        String fingerprint = normalizeBlank(request.deviceFingerprint());
        String deviceName = normalizeBlank(request.deviceName());

        boolean shouldNotifyNewDevice = fingerprint != null
                && deviceRepository.countByUser_Id(userId) > 0
                && !deviceRepository.existsByUser_IdAndDeviceFingerprint(userId, fingerprint);

        UserDevice device = deviceRepository.findByUser_IdAndFcmToken(userId, token)
                .orElseGet(() -> {
                    UserDevice created = new UserDevice();
                    created.setUser(user);
                    created.setFcmToken(token);
                    return created;
                });
        device.setPlatform(platform);
        if (deviceName != null) device.setDeviceName(deviceName);
        if (fingerprint != null) device.setDeviceFingerprint(fingerprint);
        device.setActive(true);
        device.setLastSeenAt(OffsetDateTime.now());
        UserDevice saved = deviceRepository.save(device);

        if (shouldNotifyNewDevice) {
            String label = deviceName != null ? deviceName : platform;
            publish(
                    userId,
                    NotificationCategory.UPDATES,
                    "NEW_DEVICE_LOGIN",
                    "new-device:" + fingerprint,
                    "New device sign-in",
                    "Your account was accessed from a new device (" + label + ").",
                    "/settings",
                    saved.getId().toString(),
                    true
            );
        }

        return new DeviceRegistrationResponse(saved.getId(), saved.getPlatform(), saved.getDeviceName(), saved.isActive());
    }

    @Transactional
    public void unregisterDevice(UUID userId, String fcmToken) {
        requireUser(userId);
        if (fcmToken == null || fcmToken.isBlank()) return;
        deviceRepository.findByUser_IdAndFcmToken(userId, fcmToken.trim()).ifPresent(device -> {
            device.setActive(false);
            deviceRepository.save(device);
        });
    }

    @Transactional
    public Optional<AppNotification> publish(
            UUID userId,
            NotificationCategory category,
            String kind,
            String dedupeKey,
            String title,
            String body,
            String actionRoute,
            String referenceId) {
        return publish(userId, category, kind, dedupeKey, title, body, actionRoute, referenceId, false);
    }

    @Transactional
    public Optional<AppNotification> publish(
            UUID userId,
            NotificationCategory category,
            String kind,
            String dedupeKey,
            String title,
            String body,
            String actionRoute,
            String referenceId,
            boolean bypassPreference) {
        User user = userRepository.findById(userId).orElse(null);
        if (user == null || !user.isActive()) return Optional.empty();

        NotificationPreference prefs = getOrCreatePreferences(userId);
        boolean allowedByPref = prefs.isCategoryEnabled(category);
        if (!bypassPreference && !allowedByPref) {
            // Muting notifications does not disable an explicitly linked streak feed.
            if (category == NotificationCategory.MILESTONES && referenceId != null
                    && referenceId.matches("[0-9]{1,9}")
                    && java.util.Set.of("BOOK_MILESTONE","STREAK_MILESTONE","WEEKLY_PAGES_MILESTONE").contains(kind)) {
                jdbc.update("""
                    insert into dear_life_milestone(user_id,kind,dedupe_key,reference_id)
                    select account,?,?,? from dear_life_link where account=? and state='active'
                    and jsonb_exists(grants,'streaks') on conflict(user_id,dedupe_key) do nothing
                    """,kind,dedupeKey,referenceId,userId);
            }
            return Optional.empty();
        }
        if (notificationRepository.existsByUser_IdAndDedupeKey(userId, dedupeKey)) {
            return Optional.empty();
        }

        AppNotification notification = new AppNotification();
        notification.setUser(user);
        notification.setCategory(category);
        notification.setKind(kind);
        notification.setDedupeKey(dedupeKey);
        notification.setTitle(title);
        notification.setBody(body);
        notification.setActionRoute(actionRoute);
        notification.setReferenceId(referenceId);

        AppNotification saved;
        try {
            saved = notificationRepository.saveAndFlush(notification);
        } catch (DataIntegrityViolationException duplicate) {
            return Optional.empty();
        }

        if (allowedByPref || "NEW_DEVICE_LOGIN".equals(kind)) {
            int delivered = fcmPushService.sendToUser(saved);
            if (delivered > 0) {
                saved.setPushedAt(OffsetDateTime.now());
                saved = notificationRepository.save(saved);
            }
        }
        return Optional.of(saved);
    }

    private User requireUser(UUID userId) {
        return userRepository.findById(userId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "User not found"));
    }

    private static String normalizeBlank(String value) {
        if (value == null) return null;
        String trimmed = value.trim();
        return trimmed.isEmpty() ? null : trimmed;
    }

    private NotificationResponse toDto(AppNotification n) {
        return new NotificationResponse(
                n.getId(),
                n.getCategory(),
                n.getKind(),
                n.getTitle(),
                n.getBody(),
                n.getActionRoute(),
                n.getReferenceId(),
                n.isRead(),
                n.getReadAt(),
                n.getCreatedAt()
        );
    }

    private NotificationPreferenceResponse toPreferenceDto(NotificationPreference p) {
        return new NotificationPreferenceResponse(
                p.isDailyReadingReminders(),
                p.isReadingMilestones(),
                p.isReviewReminders(),
                p.isTbrReminders(),
                p.isMonthlyReports(),
                p.isProductUpdates(),
                p.getReminderHour(),
                p.getReminderMinute(),
                p.getTimezone()
        );
    }
}
