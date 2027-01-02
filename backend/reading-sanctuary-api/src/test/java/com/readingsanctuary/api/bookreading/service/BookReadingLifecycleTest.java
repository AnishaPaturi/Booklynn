package com.readingsanctuary.api.bookreading.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.Mockito.*;

import java.time.LocalDate;
import java.util.Optional;
import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.EnumSource;

import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.enums.ReadingStatus;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.bookhistory.repository.BookReadingHistoryRepository;
import com.readingsanctuary.api.bookreading.dto.UpdateReadingRequest;

class BookReadingLifecycleTest {
    @ParameterizedTest
    @EnumSource(value = ReadingStatus.class, names = {"COMPLETED", "DNF"})
    void finishingRetainsFilesAndOriginalDates(ReadingStatus status) {
        var books = mock(BookRepository.class);
        var history = mock(BookReadingHistoryRepository.class);
        var service = new BookReadingService(books, history);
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
        when(books.findByIdAndCreatedBy_Id(bookId, userId)).thenReturn(Optional.of(book));
        service.updateReading(userId, bookId,
                new UpdateReadingRequest(status, null, null, null, null, null, null, null));
        assertEquals(status, book.getReadingStatus());
        assertEquals(start, book.getStartedAt());
        assertEquals(finish, book.getCompletedAt());
        verify(books).save(book);
        verify(books, never()).delete(book);
    }
    @Test
    void savesEpubPercentageWithoutPrintedPageCount() {
        var books = mock(BookRepository.class);
        var history = mock(BookReadingHistoryRepository.class);
        var service = new BookReadingService(books, history);
        var userId = UUID.randomUUID();
        var bookId = UUID.randomUUID();
        var book = new Book();
        book.setReadingStatus(ReadingStatus.CURRENTLY_READING);
        when(books.findByIdAndCreatedBy_Id(bookId, userId)).thenReturn(Optional.of(book));

        var response = service.updateReading(userId, bookId,
                new UpdateReadingRequest(null, null, null, null, null, null, null, null, 37.25));
        assertEquals(37.25, response.progressPercentage());
        assertEquals(37.25, service.getReading(userId, bookId).progressPercentage());

        var pdf = service.updateReading(userId, bookId,
                new UpdateReadingRequest(null, 3, 10, null, null, null, null, null));
        assertEquals(30.0, pdf.progressPercentage());
    }
}
