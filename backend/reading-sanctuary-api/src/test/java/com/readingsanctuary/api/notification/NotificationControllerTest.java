package com.readingsanctuary.api.notification;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.core.MethodParameter;
import org.springframework.http.MediaType;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.bind.support.WebDataBinderFactory;
import org.springframework.web.context.request.NativeWebRequest;
import org.springframework.web.method.support.HandlerMethodArgumentResolver;
import org.springframework.web.method.support.ModelAndViewContainer;

import com.readingsanctuary.api.notification.controller.NotificationController;
import com.readingsanctuary.api.notification.dto.NotificationDtos.*;
import com.readingsanctuary.api.notification.enums.NotificationCategory;
import com.readingsanctuary.api.notification.service.NotificationService;
import com.readingsanctuary.api.notification.service.NotificationTriggerService;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@ExtendWith(MockitoExtension.class)
class NotificationControllerTest {

    @Mock
    private NotificationService notificationService;

    @Mock
    private NotificationTriggerService triggerService;

    private MockMvc mockMvc;
    private final UUID userId = UUID.randomUUID();

    @BeforeEach
    void setUp() {
        HandlerMethodArgumentResolver jwtResolver = new HandlerMethodArgumentResolver() {
            @Override
            public boolean supportsParameter(MethodParameter parameter) {
                return parameter.hasParameterAnnotation(AuthenticationPrincipal.class);
            }

            @Override
            public Object resolveArgument(MethodParameter parameter,
                                          ModelAndViewContainer mavContainer,
                                          NativeWebRequest webRequest,
                                          WebDataBinderFactory binderFactory) {
                return Jwt.withTokenValue("mock-jwt-token")
                        .header("alg", "none")
                        .claim("sub", userId.toString())
                        .build();
            }
        };

        mockMvc = MockMvcBuilders.standaloneSetup(new NotificationController(notificationService, triggerService))
                .setCustomArgumentResolvers(jwtResolver)
                .build();
    }

    @Test
    void listNotifications_returnsItemsAndUnreadCount() throws Exception {
        UUID notifId = UUID.randomUUID();
        var item = new NotificationResponse(
                notifId, NotificationCategory.READING, "DAILY_REMINDER",
                "Time to continue reading!", "You haven't read today.",
                "/tracker/reading", null, false, null, OffsetDateTime.now()
        );
        when(notificationService.listNotifications(userId, "UNREAD"))
                .thenReturn(new NotificationListResponse(1, List.of(item)));

        mockMvc.perform(get("/api/v1/notifications").param("filter", "UNREAD"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.unreadCount").value(1))
                .andExpect(jsonPath("$.items[0].id").value(notifId.toString()))
                .andExpect(jsonPath("$.items[0].category").value("READING"));
    }

    @Test
    void markReadAndMarkAllRead_return200() throws Exception {
        UUID notifId = UUID.randomUUID();
        var item = new NotificationResponse(
                notifId, NotificationCategory.MILESTONES, "BOOK_MILESTONE",
                "Milestone", "10th book!", "/statistics", "10", true,
                OffsetDateTime.now(), OffsetDateTime.now()
        );
        when(notificationService.markRead(userId, notifId)).thenReturn(item);
        when(notificationService.markAllRead(userId)).thenReturn(3);

        mockMvc.perform(post("/api/v1/notifications/{id}/read", notifId))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.read").value(true));

        mockMvc.perform(post("/api/v1/notifications/read-all"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.updated").value(3));
    }

    @Test
    void updatePreferences_validatesAndPersists() throws Exception {
        var response = new NotificationPreferenceResponse(true, true, true, true, true, false, 21, 15, "Asia/Kolkata");
        when(notificationService.updatePreferences(eq(userId), any())).thenReturn(response);

        mockMvc.perform(put("/api/v1/notifications/preferences")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"tbrReminders":true,"reminderHour":21,"reminderMinute":15,"timezone":"Asia/Kolkata"}
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.tbrReminders").value(true))
                .andExpect(jsonPath("$.reminderHour").value(21))
                .andExpect(jsonPath("$.timezone").value("Asia/Kolkata"));
    }

    @Test
    void registerAndUnregisterDevice_returnExpectedStatuses() throws Exception {
        UUID deviceId = UUID.randomUUID();
        when(notificationService.registerDevice(eq(userId), any()))
                .thenReturn(new DeviceRegistrationResponse(deviceId, "ANDROID", "Pixel 9", true));

        mockMvc.perform(post("/api/v1/notifications/devices")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"fcmToken":"fcm-abc-123","platform":"ANDROID","deviceName":"Pixel 9","deviceFingerprint":"fp-1"}
                                """))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(deviceId.toString()))
                .andExpect(jsonPath("$.active").value(true));

        mockMvc.perform(delete("/api/v1/notifications/devices")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"fcmToken":"fcm-abc-123"}
                                """))
                .andExpect(status().isNoContent());

        verify(notificationService).unregisterDevice(userId, "fcm-abc-123");
    }
}
