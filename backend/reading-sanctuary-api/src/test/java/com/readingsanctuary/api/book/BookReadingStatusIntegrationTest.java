package com.readingsanctuary.api.book;

import static org.junit.jupiter.api.Assertions.*;
import java.time.LocalDate;
import java.util.UUID;
import jakarta.persistence.EntityManager;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.data.domain.PageRequest;
import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.enums.ReadingStatus;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.user.entity.User;
import com.readingsanctuary.api.user.repository.UserRepository;

@SpringBootTest
@Transactional
class BookReadingStatusIntegrationTest {
    @Autowired BookRepository books;
    @Autowired UserRepository users;
    @Autowired EntityManager em;

    @Test
    void readsAndUpdatesNativePostgresReadingStatus() {
        User user = new User("status-" + UUID.randomUUID() + "@booklynn.app", "hashed", "Reader", null, null, null);
        user.setActive(true);
        UUID owner = users.saveAndFlush(user).getId();
        Book book = new Book();
        book.setCreatedBy(user);
        book.setTitle("Reading status regression");
        book.setReadingStatus(ReadingStatus.COMPLETED);
        book.setCompletedAt(LocalDate.of(2026, 12, 1));
        UUID id = books.saveAndFlush(book).getId();
        em.clear();
        assertEquals(ReadingStatus.COMPLETED, books.findById(id).orElseThrow().getReadingStatus());
        assertEquals(1, books.findAllByCreatedBy_IdAndReadingStatus(owner, ReadingStatus.COMPLETED).size());
        assertEquals(1, books.findAllByCreatedBy_IdAndReadingStatusNot(owner, ReadingStatus.DELETED, PageRequest.of(0, 20)).getTotalElements());
        assertEquals(1, books.countByCreatedBy_IdAndReadingStatus(owner, ReadingStatus.COMPLETED));
        assertEquals(1, books.countCompletedBooksBetween(owner, LocalDate.of(2026, 12, 1), LocalDate.of(2026, 12, 31)));
        assertEquals(1, books.findCompletedBooksBetween(owner, LocalDate.of(2026, 12, 1), LocalDate.of(2026, 12, 31)).size());
        books.countCompletedBooksByGenre(owner, LocalDate.of(2026, 12, 1), LocalDate.of(2026, 12, 31));
        books.countCompletedBooksByAuthor(owner, LocalDate.of(2026, 12, 1), LocalDate.of(2026, 12, 31));
        assertEquals(1, books.countCompletedBooksBetween(owner, null, null));
        assertEquals(1, books.findCompletedBooksBetween(owner, null, null).size());
        books.countCompletedBooksByGenre(owner, null, null);
        books.countCompletedBooksByAuthor(owner, null, null);
        Book updated = books.findById(id).orElseThrow();
        updated.setReadingStatus(ReadingStatus.CURRENTLY_READING);
        books.saveAndFlush(updated);
        em.clear();
        assertEquals(ReadingStatus.CURRENTLY_READING, books.findById(id).orElseThrow().getReadingStatus());
    }
}
