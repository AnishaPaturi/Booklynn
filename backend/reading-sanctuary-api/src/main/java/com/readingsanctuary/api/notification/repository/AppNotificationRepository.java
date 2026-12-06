package com.readingsanctuary.api.notification.repository;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import com.readingsanctuary.api.notification.entity.AppNotification;
import com.readingsanctuary.api.notification.enums.NotificationCategory;

public interface AppNotificationRepository extends JpaRepository<AppNotification, UUID> {

    List<AppNotification> findTop100ByUser_IdOrderByCreatedAtDesc(UUID userId);

    List<AppNotification> findTop100ByUser_IdAndReadFalseOrderByCreatedAtDesc(UUID userId);

    List<AppNotification> findTop100ByUser_IdAndCategoryInOrderByCreatedAtDesc(
            UUID userId, List<NotificationCategory> categories);

    Optional<AppNotification> findByIdAndUser_Id(UUID id, UUID userId);

    boolean existsByUser_IdAndDedupeKey(UUID userId, String dedupeKey);

    long countByUser_IdAndReadFalse(UUID userId);

    @Modifying
    @Query("UPDATE AppNotification n SET n.read = true, n.readAt = :now WHERE n.user.id = :userId AND n.read = false")
    int markAllRead(@Param("userId") UUID userId, @Param("now") OffsetDateTime now);
}
