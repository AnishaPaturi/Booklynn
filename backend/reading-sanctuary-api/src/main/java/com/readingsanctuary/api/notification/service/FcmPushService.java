package com.readingsanctuary.api.notification.service;

import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.util.Base64;
import java.util.List;
import java.util.Map;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.google.auth.oauth2.GoogleCredentials;
import com.readingsanctuary.api.notification.entity.AppNotification;
import com.readingsanctuary.api.notification.entity.UserDevice;
import com.readingsanctuary.api.notification.repository.UserDeviceRepository;

@Service
public class FcmPushService {

    private static final Logger log = LoggerFactory.getLogger(FcmPushService.class);
    private static final List<String> FCM_SCOPES =
            List.of("https://www.googleapis.com/auth/firebase.messaging");

    private final UserDeviceRepository deviceRepository;
    private final ObjectMapper objectMapper = new ObjectMapper();
    private final HttpClient httpClient = HttpClient.newBuilder()
            .connectTimeout(Duration.ofSeconds(10))
            .build();

    private final GoogleCredentials credentials;
    private final String projectId;
    private final boolean enabled;

    public FcmPushService(
            UserDeviceRepository deviceRepository,
            @Value("${app.fcm.enabled:true}") boolean fcmEnabled,
            @Value("${app.fcm.project-id:}") String configuredProjectId,
            @Value("${app.fcm.service-account-json:}") String serviceAccountJson,
            @Value("${app.fcm.service-account-path:}") String serviceAccountPath) {
        this.deviceRepository = deviceRepository;

        GoogleCredentials loadedCredentials = null;
        String resolvedProjectId = configuredProjectId != null ? configuredProjectId.trim() : "";

        if (fcmEnabled) {
            String rawJson = resolveJson(serviceAccountJson, serviceAccountPath);
            if (rawJson != null && !rawJson.isBlank()) {
                try {
                    if (resolvedProjectId.isEmpty()) {
                        JsonNode node = objectMapper.readTree(rawJson);
                        if (node.hasNonNull("project_id")) {
                            resolvedProjectId = node.get("project_id").asText().trim();
                        }
                    }
                    loadedCredentials = GoogleCredentials
                            .fromStream(new ByteArrayInputStream(rawJson.getBytes(StandardCharsets.UTF_8)))
                            .createScoped(FCM_SCOPES);
                } catch (Exception ex) {
                    log.warn("FCM credentials could not be initialized; push delivery disabled: {}", ex.getMessage());
                    loadedCredentials = null;
                }
            }
        }

        this.credentials = loadedCredentials;
        this.projectId = resolvedProjectId;
        this.enabled = fcmEnabled && loadedCredentials != null && !resolvedProjectId.isEmpty();
    }

    public boolean isEnabled() {
        return enabled;
    }

    public int sendToUser(AppNotification notification) {
        if (!enabled || notification == null || notification.getUser() == null) {
            return 0;
        }
        List<UserDevice> devices = deviceRepository.findAllByUser_IdAndActiveTrue(notification.getUser().getId());
        if (devices.isEmpty()) {
            return 0;
        }

        String accessToken;
        try {
            credentials.refreshIfExpired();
            accessToken = credentials.getAccessToken().getTokenValue();
        } catch (IOException ex) {
            log.warn("Failed to obtain FCM access token: {}", ex.getMessage());
            return 0;
        }

        int delivered = 0;
        String url = "https://fcm.googleapis.com/v1/projects/" + projectId + "/messages:send";
        for (UserDevice device : devices) {
            String token = device.getFcmToken();
            if (token == null || token.isBlank() || token.startsWith("local:")) {
                continue;
            }
            try {
                String payload = buildMessageJson(token, notification);
                HttpRequest request = HttpRequest.newBuilder(URI.create(url))
                        .timeout(Duration.ofSeconds(10))
                        .header("Authorization", "Bearer " + accessToken)
                        .header("Content-Type", "application/json; charset=UTF-8")
                        .POST(HttpRequest.BodyPublishers.ofString(payload, StandardCharsets.UTF_8))
                        .build();
                HttpResponse<String> response = httpClient.send(request, HttpResponse.BodyHandlers.ofString());
                if (response.statusCode() >= 200 && response.statusCode() < 300) {
                    delivered++;
                } else {
                    log.debug("FCM returned HTTP {} for device {}: {}", response.statusCode(), device.getId(), response.body());
                    if (isStaleTokenResponse(response.statusCode(), response.body())) {
                        device.setActive(false);
                        deviceRepository.save(device);
                    }
                }
            } catch (Exception ex) {
                log.debug("FCM send failed for device {}: {}", device.getId(), ex.getMessage());
            }
        }
        return delivered;
    }

    private String buildMessageJson(String fcmToken, AppNotification notification) throws IOException {
        Map<String, Object> message = Map.of(
                "message", Map.of(
                        "token", fcmToken,
                        "notification", Map.of(
                                "title", "Booklynn",
                                "body", "Open Booklynn to see your notifications."
                        ),
                        "data", Map.of(
                                "owner", notification.getUser().getId().toString(),
                                "title", notification.getTitle(),
                                "body", notification.getBody(),
                                "id", notification.getId() != null ? notification.getId().toString() : "",
                                "category", notification.getCategory().name(),
                                "kind", notification.getKind(),
                                "actionRoute", notification.getActionRoute() != null ? notification.getActionRoute() : "/notifications",
                                "referenceId", notification.getReferenceId() != null ? notification.getReferenceId() : ""
                        ),
                        "android", Map.of(
                                "priority", "HIGH",
                                "notification", Map.of(
                                        "channel_id", "booklynn_reading"
                                )
                        )
                )
        );
        return objectMapper.writeValueAsString(message);
    }

    private static boolean isStaleTokenResponse(int statusCode, String body) {
        if (statusCode == 404) return true;
        if (statusCode == 400 && body != null) {
            return body.contains("UNREGISTERED") || body.contains("INVALID_ARGUMENT");
        }
        return false;
    }

    private static String resolveJson(String inline, String path) {
        if (inline != null && !inline.isBlank()) {
            String trimmed = inline.trim();
            if (trimmed.startsWith("{")) {
                return trimmed;
            }
            try {
                return new String(Base64.getDecoder().decode(trimmed), StandardCharsets.UTF_8);
            } catch (IllegalArgumentException ignored) {
                return trimmed;
            }
        }
        if (path != null && !path.isBlank()) {
            try {
                return Files.readString(Path.of(path.trim()), StandardCharsets.UTF_8);
            } catch (IOException ignored) {
                return null;
            }
        }
        return null;
    }
}
