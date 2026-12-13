package com.readingsanctuary.api.bookshelf;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.UUID;

import jakarta.persistence.EntityManager;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpStatus;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.bookshelf.dto.CreateBookshelfRequest;
import com.readingsanctuary.api.bookshelf.dto.UpdateBookshelfRequest;
import com.readingsanctuary.api.bookshelf.service.BookshelfService;
import com.readingsanctuary.api.user.entity.User;
import com.readingsanctuary.api.user.repository.UserRepository;

@SpringBootTest
@Transactional
class BookshelfArrangementIntegrationTest {
    @Autowired BookshelfService shelves;
    @Autowired UserRepository users;
    @Autowired EntityManager entityManager;

    @Test
    void persistsArrangementAcrossReadsAndProtectsItFromOtherAccounts() {
        UUID owner = createAccount();
        UUID otherAccount = createAccount();
        var shelf = shelves.create(owner, new CreateBookshelfRequest(
                "Reading room", null, null, null, null, null, null, null, null, null, null));
        assertNull(shelf.arrangementConfig());

        String arrangement = "{\"version\":1,\"rows\":3}";
        var update = new UpdateBookshelfRequest(
                null, null, null, null, null, null, null, null, null, null, arrangement);
        shelves.update(owner, shelf.id(), update);
        entityManager.flush();
        entityManager.clear();

        var reloaded = shelves.getAll(owner).getFirst();
        assertEquals(shelf.id(), reloaded.id());
        assertEquals("Reading room", reloaded.name());
        assertEquals(arrangement, reloaded.arrangementConfig());
        assertTrue(shelves.getAll(otherAccount).isEmpty());
        var rejected = assertThrows(ResponseStatusException.class,
                () -> shelves.update(otherAccount, shelf.id(), update));
        assertEquals(HttpStatus.NOT_FOUND, rejected.getStatusCode());
    }

    private UUID createAccount() {
        User user = new User("shelf-" + UUID.randomUUID() + "@booklynn.app",
                "hashed", "Reader", null, null, null);
        user.setActive(true);
        return users.saveAndFlush(user).getId();
    }
}
