package com.readingsanctuary.api.notification.controller;

import java.util.Map;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

import com.readingsanctuary.api.notification.dto.NotificationDtos.*;
import com.readingsanctuary.api.notification.service.NotificationService;
import com.readingsanctuary.api.notification.service.NotificationTriggerService;

import jakarta.validation.Valid;

@RestController
@RequestMapping("/api/v1/notifications")
public class NotificationController {

    private final NotificationService notificationService;
    private final NotificationTriggerService triggerService;

    public NotificationController(
            NotificationService notificationService,
            NotificationTriggerService triggerService) {
        this.notificationService = notificationService;
        this.triggerService = triggerService;
    }

    @GetMapping
    public NotificationListResponse list(
            @AuthenticationPrincipal Jwt jwt,
            @RequestParam(defaultValue = "ALL") String filter) {
        return notificationService.listNotifications(UUID.fromString(jwt.getSubject()), filter);
    }

    @PostMapping("/{id}/read")
    public NotificationResponse markRead(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID id) {
        return notificationService.markRead(UUID.fromString(jwt.getSubject()), id);
    }

    @PostMapping("/read-all")
    public Map<String, Integer> markAllRead(@AuthenticationPrincipal Jwt jwt) {
        int updated = notificationService.markAllRead(UUID.fromString(jwt.getSubject()));
        return Map.of("updated", updated);
    }

    @GetMapping("/preferences")
    public NotificationPreferenceResponse getPreferences(@AuthenticationPrincipal Jwt jwt) {
        return notificationService.getPreferences(UUID.fromString(jwt.getSubject()));
    }

    @PutMapping("/preferences")
    public NotificationPreferenceResponse updatePreferences(
            @AuthenticationPrincipal Jwt jwt,
            @Valid @RequestBody NotificationPreferenceRequest request) {
        return notificationService.updatePreferences(UUID.fromString(jwt.getSubject()), request);
    }

    @PostMapping("/devices")
    public ResponseEntity<DeviceRegistrationResponse> registerDevice(
            @AuthenticationPrincipal Jwt jwt,
            @Valid @RequestBody RegisterDeviceRequest request) {
        DeviceRegistrationResponse response =
                notificationService.registerDevice(UUID.fromString(jwt.getSubject()), request);
        return ResponseEntity.status(HttpStatus.CREATED).body(response);
    }

    @DeleteMapping("/devices")
    public ResponseEntity<Void> unregisterDevice(
            @AuthenticationPrincipal Jwt jwt,
            @Valid @RequestBody UnregisterDeviceRequest request) {
        notificationService.unregisterDevice(UUID.fromString(jwt.getSubject()), request.fcmToken());
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/evaluate")
    public NotificationListResponse evaluate(@AuthenticationPrincipal Jwt jwt) {
        UUID userId = UUID.fromString(jwt.getSubject());
        triggerService.evaluateForUser(userId);
        return notificationService.listNotifications(userId, "ALL");
    }
}
