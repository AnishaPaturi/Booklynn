package com.readingsanctuary.api.bookreading.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.Mockito.*;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.EnumSource;

import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.enums.ReadingStatus;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.bookfile.entity.BookFile;
import com.readingsanctuary.api.bookfile.repository.BookFileRepository;
import com.readingsanctuary.api.bookhistory.repository.BookReadingHistoryRepository;
import com.readingsanctuary.api.bookreading.dto.UpdateReadingRequest;
import com.readingsanctuary.api.user.service.AccountStorageCleanup;

class BookReadingLifecycleTest {
    @ParameterizedTest
    @EnumSource(value = ReadingStatus.class, names = {"COMPLETED", "DNF"})
    void retiringFilesKeepsTheBookAndOriginalDates(ReadingStatus status) {
        var books = mock(BookRepository.class);
        var history = mock(BookReadingHistoryRepository.class);
        var files = mock(BookFileRepository.class);
        var cleanup = mock(AccountStorageCleanup.class);
        var service = new BookReadingService(books, history);
        service.configureAttachmentCleanup(files, cleanup);
        var userId = UUID.randomUUID();
        var bookId = UUID.randomUUID();
        var book = new Book();
        var start = LocalDate.of(2025, 2, 1);
        var finish = start.plusDays(3);
        book.setStartedAt(start);
        book.setCompletedAt(finish);
        book.setReadingStatus(ReadingStatus.CURRENTLY_READING);
        book.setCurrentPage(3);
        book.setTotalPages(10);
        var epub = new BookFile();
        epub.setStorageKey("books/example.epub");
        var attachments = List.of(epub);
        when(books.findByIdAndCreatedBy_Id(bookId, userId)).thenReturn(Optional.of(book));
        when(files.findAllByBook_Id(bookId)).thenReturn(attachments);
        service.updateReading(userId, bookId,
                new UpdateReadingRequest(status, null, null, null, null, null, null, null));
        assertEquals(status, book.getReadingStatus());
        assertEquals(start, book.getStartedAt());
        assertEquals(finish, book.getCompletedAt());
        verify(books).save(book);
        verify(books, never()).delete(book);
        verify(cleanup).enqueue(false, "books/example.epub");
        verify(files).deleteAll(attachments);
    }
}
