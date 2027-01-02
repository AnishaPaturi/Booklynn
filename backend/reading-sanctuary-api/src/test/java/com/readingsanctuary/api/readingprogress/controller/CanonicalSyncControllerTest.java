package com.readingsanctuary.api.readingprogress.controller;

import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.server.ResponseStatusException;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class CanonicalSyncControllerTest {
    @Test
    void missingOrForeignBookBlocksAllPositionAndAlignmentAccess() {
        var db = mock(JdbcTemplate.class);
        var controller = new CanonicalSyncController(db, null);
        var jwt = mock(Jwt.class);
        var owner = UUID.randomUUID();
        when(jwt.getSubject()).thenReturn(owner.toString());
        var id = UUID.randomUUID();
        assertThrows(ResponseStatusException.class, () -> controller.getPosition(jwt, id));
        assertThrows(ResponseStatusException.class, () -> controller.upsertPosition(jwt, id, null));
        assertThrows(ResponseStatusException.class, () -> controller.getAlignments(jwt, id));
        assertThrows(ResponseStatusException.class, () -> controller.saveAlignment(jwt, id, null));
        verify(db, times(4)).queryForList(contains("created_by=? AND deleted_at IS NULL"),
                eq(UUID.class), eq(id), eq(owner));
        verifyNoMoreInteractions(db);
    }
}
