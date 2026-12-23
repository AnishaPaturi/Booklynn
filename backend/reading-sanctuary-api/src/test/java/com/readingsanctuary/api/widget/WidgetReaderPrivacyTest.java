package com.readingsanctuary.api.widget;

import java.util.Map;
import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;

import com.readingsanctuary.api.user.entity.User;
import com.readingsanctuary.api.user.repository.UserRepository;

import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest
@Transactional
class WidgetReaderPrivacyTest {

    @Autowired WidgetReaderController reader;
    @Autowired WidgetTokenService tokens;
    @Autowired UserRepository users;
    @Autowired JdbcTemplate db;

    private UUID createUser() {
        User user = new User(
            "reader-" + UUID.randomUUID() + "@booklynn.app",
            "hashed", "Reader", null, null, null
        );

        user.setActive(true);
        return users.saveAndFlush(user).getId();
    }

    private Jwt jwt(UUID user) {
        return Jwt.withTokenValue("test")
            .header("alg", "HS256")
            .subject(user.toString())
            .build();
    }

    private WidgetReaderController.Snapshot snapshot() {
        return new WidgetReaderController.Snapshot(
            "Test Book",
            "test-book",
            "test-file",
            "EPUB",
            5,
            100,
            "Private reading excerpt",
            false
        );
    }

    @Test
    void sharingIsDisabledByDefault() {
        UUID user = createUser();
        var token = tokens.issue(user, "Scriptable");

        reader.publish(jwt(user), snapshot());

        assertEquals(
            Map.of("available", false),
            reader.reader(token.token()).getBody()
        );
    }

    @Test
    void enabledSharingIsRestrictedToOwner() {
        UUID owner = createUser();
        UUID stranger = createUser();

        reader.preferences(jwt(owner),
            new WidgetReaderController.Preference(true));

        reader.publish(jwt(owner), snapshot());

        var ownerToken = tokens.issue(owner, "Scriptable");
        var strangerToken = tokens.issue(stranger, "Scriptable");

        var response = reader.reader(ownerToken.token());

        assertEquals("no-store",
            response.getHeaders().getCacheControl());

        assertEquals("Private reading excerpt",
            ((Map<?, ?>) response.getBody()).get("excerpt"));

        assertEquals(
            Map.of("available", false),
            reader.reader(strangerToken.token()).getBody()
        );
    }

    @Test
    void disablingSharingDeletesStoredExcerpt() {
        UUID user = createUser();
        var token = tokens.issue(user, "Scriptable");

        reader.preferences(jwt(user),
            new WidgetReaderController.Preference(true));

        reader.publish(jwt(user), snapshot());

        reader.preferences(jwt(user),
            new WidgetReaderController.Preference(false));

        reader.publish(jwt(user), snapshot());

        assertEquals(
            Map.of("available", false),
            reader.reader(token.token()).getBody()
        );

        assertEquals(0L, db.queryForObject(
            "SELECT count(*) FROM widget_reader_snapshots WHERE user_id = ?",
            Long.class, user
        ));
    }
}