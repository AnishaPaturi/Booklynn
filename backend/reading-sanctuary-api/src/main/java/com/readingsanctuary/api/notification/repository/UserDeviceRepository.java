package com.readingsanctuary.api.notification.repository;

import java.util.List;
import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

import com.readingsanctuary.api.notification.entity.UserDevice;

public interface UserDeviceRepository extends JpaRepository<UserDevice, UUID> {

    List<UserDevice> findAllByUser_IdAndActiveTrue(UUID userId);

    Optional<UserDevice> findByUser_IdAndFcmToken(UUID userId, String fcmToken);

    boolean existsByUser_IdAndDeviceFingerprint(UUID userId, String deviceFingerprint);

    long countByUser_Id(UUID userId);
}
