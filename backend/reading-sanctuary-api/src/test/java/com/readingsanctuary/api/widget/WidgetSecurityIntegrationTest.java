package com.readingsanctuary.api.widget;

import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.user.entity.User;
import com.readingsanctuary.api.user.repository.UserRepository;
import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.repository.BookRepository;

import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest
@Transactional
class WidgetSecurityIntegrationTest {

    @Autowired WidgetTokenService tokens;
    @Autowired WidgetCoverController covers;
    @Autowired UserRepository users;
    @Autowired BookRepository books;
    @Autowired JdbcTemplate db;

    private User createUser() {
        User user = new User(
            "widget-" + UUID.randomUUID() + "@booklynn.app",
            "hashed", "Widget Reader", null, null, null
        );

        user.setActive(true);
        return users.saveAndFlush(user);
    }

    private void assertUnauthorized(String token) {
        var error = assertThrows(
            ResponseStatusException.class,
            () -> tokens.authenticate(token)
        );

        assertEquals(401, error.getStatusCode().value());
    }

    @Test
    void tokenAuthenticatesOnlyItsOwner() {
        User first = createUser();
        User second = createUser();

        var a = tokens.issue(first.getId(), "Scriptable");
        var b = tokens.issue(second.getId(), "Scriptable");

        assertEquals(first.getId(),
            tokens.authenticate(a.token()));

        assertEquals(second.getId(),
            tokens.authenticate(b.token()));

        assertNotEquals(a.token(), b.token());
    }

    @Test
    void databaseStoresHashInsteadOfRawToken() {
        User user = createUser();
        var issued = tokens.issue(user.getId(), "Scriptable");

        String stored = db.queryForObject(
            "SELECT token_hash FROM widget_access_tokens WHERE id = ?",
            String.class, issued.id()
        );

        assertNotNull(stored);
        assertEquals(64, stored.length());
        assertNotEquals(issued.token(), stored);
    }

    @Test
    void expiredTokenIsRejected() {
        User user = createUser();
        var issued = tokens.issue(user.getId(), "Scriptable");

        db.update(
            "UPDATE widget_access_tokens SET expires_at = now() - interval '1 day' WHERE id = ?",
            issued.id()
        );

        assertUnauthorized(issued.token());
    }

    @Test
    void revokedTokenIsRejected() {
        User user = createUser();
        var issued = tokens.issue(user.getId(), "Scriptable");

        tokens.revoke(user.getId(), issued.id());

        assertUnauthorized(issued.token());
    }

    @Test
    void anotherAccountCannotRevokeToken() {
        User owner = createUser();
        User stranger = createUser();

        var issued = tokens.issue(owner.getId(), "Scriptable");

        tokens.revoke(stranger.getId(), issued.id());

        assertEquals(owner.getId(),
            tokens.authenticate(issued.token()));
    }

    @Test
    void anotherAccountCannotAccessPrivateCover() {
        User owner = createUser();
        User stranger = createUser();

        Book book = new Book();
        book.setCreatedBy(owner);
        book.setTitle("Private widget test book");
        book.setCoverStorageKey("covers/private-test.jpg");
        book.setCoverContentType("image/jpeg");

        UUID bookId = books.saveAndFlush(book).getId();

        var issued = tokens.issue(
            stranger.getId(), "Scriptable"
        );

        var error = assertThrows(
            ResponseStatusException.class,
            () -> covers.cover(issued.token(), bookId)
        );

        assertTrue(
            error.getStatusCode().value() == 404 ||
            error.getStatusCode().value() == 403
        );
    }
}