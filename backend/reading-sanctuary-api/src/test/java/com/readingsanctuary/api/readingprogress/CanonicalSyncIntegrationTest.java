package com.readingsanctuary.api.readingprogress;

import java.math.BigDecimal;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;
import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.user.entity.User;
import com.readingsanctuary.api.user.repository.UserRepository;
import com.readingsanctuary.api.readingprogress.controller.CanonicalSyncController;
import com.readingsanctuary.api.readingprogress.controller.CanonicalSyncController.CanonicalPositionRequest;
import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest
@Transactional
class CanonicalSyncIntegrationTest {
    @Autowired CanonicalSyncController sync;
    @Autowired UserRepository users;
    @Autowired BookRepository books;

    private User user() {
        User u = new User("canonical-" + UUID.randomUUID() + "@booklynn.app", "hashed", "Reader", null, null, null);
        u.setActive(true);
        return users.saveAndFlush(u);
    }
    private Jwt jwt(User u) {
        return Jwt.withTokenValue("test").header("alg", "HS256").subject(u.getId().toString()).build();
    }
    private UUID book(User u) {
        Book b = new Book();
        b.setCreatedBy(u);
        b.setTitle("Canonical regression");
        return books.saveAndFlush(b).getId();
    }
    private CanonicalPositionRequest position(String mode, int pct, boolean backward, Long version, String fraction) {
        return new CanonicalPositionRequest(null, null, "chapter:39", 39, new BigDecimal(fraction),
            null, null, 0, "Chapter 39", null, null, null, null, null, null,
            BigDecimal.valueOf(pct), backward, mode, null, BigDecimal.ZERO, "UNALIGNED", version);
    }
    @Test
    void roundTripAcrossModesAndRejectAccidentalRewind() {
        User u = user();
        UUID id = book(u);
        Jwt j = jwt(u);
        assertEquals(false, sync.getPosition(j, id).get("exists"));
        long version = 0;
        for (String mode : new String[]{"AUDIOBOOK", "EPUB", "PDF", "TTS", "AI_MULTI_VOICE"}) {
            var result = sync.upsertPosition(j, id, position(mode, 70, false, version, "0.5"));
            assertEquals(mode, result.get("last_active_mode"));
            assertEquals("chapter:39", result.get("chapter_id"));
            assertEquals(0, new BigDecimal("0.5").compareTo((BigDecimal) result.get("chapter_fraction")));
            assertEquals(++version, ((Number) result.get("version")).longValue());
        }
        var rejected = sync.upsertPosition(j, id, position("PDF", 30, false, version, "0.1"));
        assertEquals(70, ((Number) rejected.get("overall_percentage")).intValue());
        var reread = sync.upsertPosition(j, id, position("PDF", 30, true, version, "0.1"));
        assertEquals(30, ((Number) reread.get("overall_percentage")).intValue());
        assertEquals(70, ((Number) reread.get("furthest_percentage")).intValue());
        assertEquals(false, sync.getPosition(jwt(user()), id).get("exists"));
    }
    private CanonicalPositionRequest aligned(String mode, int chapter, int pct, long version, String fraction) {
        return new CanonicalPositionRequest(null, null, "chapter:" + chapter, chapter, new BigDecimal(fraction),
            null, null, 0, "Chapter " + chapter, null, null, null, null, null, null,
            BigDecimal.valueOf(pct), false, mode, null, new BigDecimal("0.95"), "ALIGNED", version);
    }
    @Test
    void alignedChaptersOverrideEditionPercentages() {
        User u = user();
        UUID id = book(u);
        Jwt j = jwt(u);
        sync.upsertPosition(j, id, aligned("PDF", 30, 70, 0, "0.9"));
        var advanced = sync.upsertPosition(j, id, aligned("AUDIOBOOK", 39, 40, 1, "0.2"));
        assertEquals("chapter:39", advanced.get("chapter_id"));
        assertEquals(40, ((Number) advanced.get("overall_percentage")).intValue());
        assertEquals(70, ((Number) advanced.get("furthest_percentage")).intValue());
        var within = sync.upsertPosition(j, id, aligned("EPUB", 39, 35, 2, "0.5"));
        assertEquals(3L, ((Number) within.get("version")).longValue());
        var stale = sync.upsertPosition(j, id, aligned("PDF", 30, 90, 3, "0.9"));
        assertEquals("chapter:39", stale.get("chapter_id"));
        assertEquals(3L, ((Number) stale.get("version")).longValue());
    }
    @Test
    void isolatesCanonicalWritesAndAlignmentMapsByOwner() {
        User owner = user();
        UUID id = book(owner);
        Jwt authorized = jwt(owner);
        Jwt stranger = jwt(user());
        var alignment = new CanonicalSyncController.AlignmentRequest(
            "PDF", "EPUB", "READY", new BigDecimal("0.95"), "[]", 0L);
        sync.upsertPosition(authorized, id, position("PDF", 70, false, 0L, "0.5"));
        assertEquals(true, sync.saveAlignment(authorized, id, alignment).get("saved"));
        assertEquals(1, sync.getAlignments(authorized, id).size());
        assertEquals(404, assertThrows(ResponseStatusException.class,
            () -> sync.upsertPosition(stranger, id, position("PDF", 90, false, 0L, "0.8")))
            .getStatusCode().value());
        assertEquals(404, assertThrows(ResponseStatusException.class,
            () -> sync.getAlignments(stranger, id)).getStatusCode().value());
        assertEquals(404, assertThrows(ResponseStatusException.class,
            () -> sync.saveAlignment(stranger, id, alignment)).getStatusCode().value());
        assertEquals(70, ((Number) sync.getPosition(authorized, id).get("overall_percentage")).intValue());
    }
    @Test
    void rejectsStaleVersion() {
        User u = user();
        UUID id = book(u);
        Jwt j = jwt(u);
        sync.upsertPosition(j, id, position("PDF", 70, false, 0L, "0.5"));
        var error = assertThrows(ResponseStatusException.class,
            () -> sync.upsertPosition(j, id, position("EPUB", 80, false, 0L, "0.6")));
        assertEquals(409, error.getStatusCode().value());
    }
    @Test
    void rejectsInvalidFraction() {
        User u = user();
        UUID id = book(u);
        var error = assertThrows(ResponseStatusException.class,
            () -> sync.upsertPosition(jwt(u), id, position("PDF", 70, false, 0L, "1.0")));
        assertEquals(400, error.getStatusCode().value());
    }
}
