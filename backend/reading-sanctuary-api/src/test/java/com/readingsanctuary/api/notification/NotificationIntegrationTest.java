package com.readingsanctuary.api.notification;

import static org.junit.jupiter.api.Assertions.*;

import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.transaction.annotation.Transactional;

import com.readingsanctuary.api.notification.dto.NotificationDtos.*;
import com.readingsanctuary.api.notification.enums.NotificationCategory;
import com.readingsanctuary.api.notification.repository.AppNotificationRepository;
import com.readingsanctuary.api.notification.service.NotificationService;
import com.readingsanctuary.api.user.entity.User;
import com.readingsanctuary.api.user.repository.UserRepository;

@SpringBootTest
@Transactional
class NotificationIntegrationTest {

    @Autowired private NotificationService notificationService;
    @Autowired private org.springframework.jdbc.core.JdbcTemplate jdbc;

    @Test
    void mutedMilestonesRespectSeparateExportConsent() {
        userRepository.flush();
        var owner=user.getId();
        notificationService.updatePreferences(owner,
            new NotificationPreferenceRequest(false,false,false,false,false,false,19,30,"UTC"));
        jdbc.update("""
            insert into dear_life_link(account,connection_id,linked,zone,history,grants,state)
            values(?,?,now(),'UTC',0,'[]','active')
            """,owner,UUID.randomUUID());
        for(int i=0;i<3;i++){
            if(i==1)jdbc.update("update dear_life_link set grants=jsonb_build_array('streaks') where account=?",owner);
            assertTrue(notificationService.publish(owner,NotificationCategory.MILESTONES,
                "STREAK_MILESTONE","seven","Private","Private","/statistics","7").isEmpty());
            assertEquals(i==0?0:1,jdbc.queryForObject(
                "select count(*) from dear_life_outbox where account=? and kind='milestone'",Integer.class,owner));
        }
    }
    @Autowired private UserRepository userRepository;
    @Autowired private AppNotificationRepository notificationRepository;

    private User user;

    @BeforeEach
    void setUp() {
        User u = new User("notif-" + UUID.randomUUID() + "@booklynn.app", "hashed", "Reader", null, null, null);
        u.setActive(true);
        user = userRepository.save(u);
    }

    @Test
    void preferencesDefaultMatchSpec_andDeduplicationPreventsDuplicates() {
        NotificationPreferenceResponse prefs = notificationService.getPreferences(user.getId());
        assertTrue(prefs.dailyReadingReminders());
        assertTrue(prefs.readingMilestones());
        assertTrue(prefs.reviewReminders());
        assertFalse(prefs.tbrReminders());
        assertTrue(prefs.monthlyReports());
        assertFalse(prefs.productUpdates());

        var first = notificationService.publish(
                user.getId(), NotificationCategory.READING, "DAILY_REMINDER",
                "daily:2026-12-05", "Time to continue reading!", "Your book is waiting.",
                "/tracker/reading", null);
        var duplicate = notificationService.publish(
                user.getId(), NotificationCategory.READING, "DAILY_REMINDER",
                "daily:2026-12-05", "Time to continue reading!", "Your book is waiting.",
                "/tracker/reading", null);

        assertTrue(first.isPresent());
        assertTrue(duplicate.isEmpty());
        assertEquals(1, notificationRepository.countByUser_IdAndReadFalse(user.getId()));
    }

    @Test
    void newDeviceLogin_emitsUpdateNotification_andMarkReadWorks() {
        notificationService.registerDevice(user.getId(),
                new RegisterDeviceRequest("token-1", "ANDROID", "Pixel 8", "fp-device-1"));
        assertEquals(0, notificationService.listNotifications(user.getId(), "UPDATES").items().size());

        notificationService.registerDevice(user.getId(),
                new RegisterDeviceRequest("token-2", "WEB", "Chrome", "fp-device-2"));
        var updates = notificationService.listNotifications(user.getId(), "UPDATES").items();
        assertEquals(1, updates.size());
        assertEquals("NEW_DEVICE_LOGIN", updates.getFirst().kind());
        assertFalse(updates.getFirst().read());

        var readOne = notificationService.markRead(user.getId(), updates.getFirst().id());
        assertTrue(readOne.read());
        assertEquals(0, notificationService.listNotifications(user.getId(), "UNREAD").unreadCount());
    }

    @Test
    void updatePreferences_persistsAcrossReads() {
        var updated = notificationService.updatePreferences(user.getId(),
                new NotificationPreferenceRequest(false, true, false, true, true, true, 19, 30, "Asia/Kolkata"));
        assertFalse(updated.dailyReadingReminders());
        assertTrue(updated.tbrReminders());
        assertTrue(updated.productUpdates());
        assertEquals(19, updated.reminderHour());
        assertEquals(30, updated.reminderMinute());
        assertEquals("Asia/Kolkata", updated.timezone());
    }
}
