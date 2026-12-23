package com.readingsanctuary.api.widget;

import java.util.List;
import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.web.server.ResponseStatusException;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

class WidgetTokenServiceTest {

    private JdbcTemplate db;
    private WidgetTokenService service;

    @BeforeEach
    void setup() {
        db = mock(JdbcTemplate.class);
        service = new WidgetTokenService(db);
    }

    @Test
    void rejectsMissingToken() {
        var error = assertThrows(
            ResponseStatusException.class,
            () -> service.authenticate(null)
        );
        assertEquals(401, error.getStatusCode().value());
        verifyNoInteractions(db);
    }

    @Test
    void rejectsMalformedToken() {
        var error = assertThrows(
            ResponseStatusException.class,
            () -> service.authenticate("invalid")
        );
        assertEquals(401, error.getStatusCode().value());
        verifyNoInteractions(db);
    }

    @Test
    void issuesUniqueTokens() {
        UUID user = UUID.randomUUID();

        var first = service.issue(user, "Scriptable");
        var second = service.issue(user, "Scriptable");

        assertNotEquals(first.token(), second.token());
        assertNotEquals(first.id(), second.id());
        assertEquals(43, first.token().length());
        assertTrue(first.token().matches("[A-Za-z0-9_-]{43}"));
    }

    @Test
    @SuppressWarnings("unchecked")
    void rejectsTokenWithoutActiveDatabaseRecord() {
        when(db.query(
            anyString(),
            any(RowMapper.class),
            anyString()
        )).thenReturn(List.of());

        var error = assertThrows(
            ResponseStatusException.class,
            () -> service.authenticate("A".repeat(43))
        );

        assertEquals(401, error.getStatusCode().value());
    }

    @Test
    @SuppressWarnings("unchecked")
    void authenticatesActiveTokenOwner() {
        UUID owner = UUID.randomUUID();

        when(db.query(
            anyString(),
            any(RowMapper.class),
            anyString()
        )).thenReturn(List.of(owner));

        assertEquals(
            owner,
            service.authenticate("A".repeat(43))
        );
    }

    @Test
    void revocationIsRestrictedToOwner() {
        UUID owner = UUID.randomUUID();
        UUID token = UUID.randomUUID();

        service.revoke(owner, token);

        verify(db).update(
            contains("user_id = ?"),
            eq(token),
            eq(owner)
        );
    }
}