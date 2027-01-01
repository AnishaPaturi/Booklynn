package com.readingsanctuary.api.bookreading.service;

import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.bookfile.repository.BookFileRepository;
import com.readingsanctuary.api.user.service.AccountStorageCleanup;
import com.readingsanctuary.api.book.enums.ReadingStatus;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.bookhistory.entity.BookReadingHistory;
import com.readingsanctuary.api.bookhistory.repository.BookReadingHistoryRepository;
import com.readingsanctuary.api.bookreading.dto.ReadingHistoryResponse;
import com.readingsanctuary.api.bookreading.dto.ReadingResponse;
import com.readingsanctuary.api.bookreading.dto.UpdateReadingRequest;
import com.readingsanctuary.api.sync.service.SyncChangePublisher;

@Service
public class BookReadingService {

    private final BookRepository bookRepository;
    private final BookReadingHistoryRepository historyRepository;
    private final SyncChangePublisher changePublisher;
    private BookFileRepository files;
    private AccountStorageCleanup cleanup;

    @org.springframework.beans.factory.annotation.Value("${app.storage.retire-on-finish:false}")
    private boolean retireOnFinish = true;

    @Autowired
    void configureAttachmentCleanup(BookFileRepository files, AccountStorageCleanup cleanup) {
        this.files = files;
        this.cleanup = cleanup;
    }

    public BookReadingService(
            BookRepository bookRepository,
            BookReadingHistoryRepository historyRepository) {
        this(bookRepository, historyRepository, null);
    }

    @Autowired
    public BookReadingService(
            BookRepository bookRepository,
            BookReadingHistoryRepository historyRepository,
            @Autowired(required = false) SyncChangePublisher changePublisher) {

        this.bookRepository = bookRepository;
        this.historyRepository = historyRepository;
        this.changePublisher = changePublisher;
    }

    @Transactional
    public ReadingResponse updateReading(
            UUID userId,
            UUID bookId,
            UpdateReadingRequest request) {

        Book book = getOwnedBook(bookId, userId);

        ReadingStatus previousStatus = book.getReadingStatus();
        if (book.getDeletedAt() != null || previousStatus == ReadingStatus.DELETED) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Restore the book before changing its reading status");
        }

        Integer newCurrentPage = request.currentPage() != null
                ? request.currentPage()
                : book.getCurrentPage();

        Integer newTotalPages = request.totalPages() != null
                ? request.totalPages()
                : book.getTotalPages();

        if (newCurrentPage == null || newCurrentPage < 0) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST, "Current page cannot be negative");
        }

        if (newTotalPages != null) {
            if (newTotalPages <= 0) {
                throw new ResponseStatusException(
                        HttpStatus.BAD_REQUEST, "Total pages must be positive");
            }

            if (newCurrentPage > newTotalPages) {
                throw new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "Current page cannot exceed total pages");
            }
        }

        ReadingStatus newStatus = request.status() != null
                ? request.status()
                : previousStatus;

        if (newStatus == ReadingStatus.COMPLETED) {
            if (newTotalPages != null) {
                newCurrentPage = newTotalPages;
            }
        }

        if (newStatus == ReadingStatus.COMPLETED
                && newTotalPages != null
                && newCurrentPage < newTotalPages) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Complete the final page before marking the book completed");
        }

        LocalDate today = LocalDate.now();

        if (request.startedAt() != null) {
            book.setStartedAt(request.startedAt());
        }

        if (newStatus == ReadingStatus.COMPLETED) {
            if (request.completedAt() != null) {
                book.setCompletedAt(request.completedAt());
            } else if (book.getCompletedAt() == null) {
                book.setCompletedAt(today);
            }
        } else if (request.completedAt() != null) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Completion date is only valid for completed books");
        }

        if (book.getStartedAt() != null
                && book.getCompletedAt() != null
                && book.getCompletedAt().isBefore(book.getStartedAt())) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Completion date cannot be before start date");
        }

        if (newStatus == ReadingStatus.DNF) {
            if (request.dnfAt() != null) {
                book.setDnfAt(request.dnfAt());
            } else if (previousStatus != ReadingStatus.DNF || book.getDnfAt() == null) {
                book.setDnfAt(OffsetDateTime.now());
            }
            if (request.dnfReason() != null) {
                book.setDnfReason(request.dnfReason());
            }
            if (request.dnfNotes() != null) {
                book.setDnfNotes(request.dnfNotes());
            }
        } else if (previousStatus == ReadingStatus.DNF) {
            book.setDnfAt(null);
            book.setDnfReason(null);
            book.setDnfNotes(null);
        }

        book.setReadingStatus(newStatus);
        book.setCurrentPage(newCurrentPage);
        book.setTotalPages(newTotalPages);

        if (request.currentPage() != null
                || request.status() != null) {
            book.setLastReadAt(OffsetDateTime.now());
        }

        if (previousStatus != newStatus) {
            BookReadingHistory history = new BookReadingHistory();
            history.setBook(book);
            history.setPreviousStatus(
                    previousStatus == null ? null : previousStatus.name());
            history.setNewStatus(newStatus.name());
            history.setCurrentPage(newCurrentPage);

            historyRepository.save(history);
        }

        bookRepository.save(book);

        // Attachment retirement on completion/DNF is configurable and disabled by default
        // so Journal entries, reading positions, and resume workflows remain intact.
        if (retireOnFinish
                && (request.status() == ReadingStatus.COMPLETED || request.status() == ReadingStatus.DNF)
                && files != null && cleanup != null) {
            var attachments = files.findAllByBook_Id(bookId);
            for (var attachment : attachments) {
                cleanup.enqueue(false, attachment.getStorageKey());
            }
            files.deleteAll(attachments);
        }

        ReadingResponse response = toResponse(book);
        if (changePublisher != null) {
            changePublisher.publishUpdate(userId, "BOOK", book.getId().toString(), 2L, response);
        }

        return response;
    }

    @Transactional(readOnly = true)
    public ReadingResponse getReading(UUID userId, UUID bookId) {
        return toResponse(getOwnedBook(bookId, userId));
    }

    @Transactional(readOnly = true)
    public List<ReadingResponse> getBooksByStatus(
            UUID userId,
            ReadingStatus status) {

        return bookRepository
                .findAllByCreatedBy_IdAndReadingStatus(userId, status)
                .stream()
                .map(this::toResponse)
                .toList();
    }

    @Transactional(readOnly = true)
    public List<ReadingHistoryResponse> getReadingHistory(
            UUID userId,
            UUID bookId) {

        getOwnedBook(bookId, userId);

        return historyRepository
                .findAllByBook_IdOrderByChangedAtDesc(bookId)
                .stream()
                .map(history -> new ReadingHistoryResponse(
                        history.getId(),
                        history.getPreviousStatus(),
                        history.getNewStatus(),
                        history.getCurrentPage(),
                        history.getChangedAt()))
                .toList();
    }

    @Transactional(readOnly = true)
    public List<ReadingHistoryResponse> getHistory(
            UUID userId,
            UUID bookId) {
        return getReadingHistory(userId, bookId);
    }

    private Book getOwnedBook(UUID bookId, UUID userId) {
        return bookRepository.findByIdAndCreatedBy_Id(bookId, userId)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND, "Book not found"));
    }

    @Transactional(readOnly = true)
    public java.util.Map<UUID, ReadingResponse> getLibraryReading(
            UUID userId, List<Book> books) {

        var histories = historyRepository.findAllForLibrary(userId)
                .stream()
                .collect(java.util.stream.Collectors.groupingBy(
                        entry -> entry.getBook().getId()));

        var result = new java.util.HashMap<UUID, ReadingResponse>();

        for (Book book : books) {
            if (!userId.equals(book.getCreatedBy().getId())) {
                throw new ResponseStatusException(
                        HttpStatus.FORBIDDEN, "Book access denied");
            }

            result.put(book.getId(), toResponse(
                    book,
                    histories.getOrDefault(book.getId(), List.of())));
        }

        return result;
    }

    private ReadingResponse toResponse(Book book) {
        return toResponse(
                book,
                historyRepository.findAllByBook_IdOrderByChangedAtDesc(book.getId()));
    }

    private ReadingResponse toResponse(
            Book book, List<BookReadingHistory> timeline) {
        Double percentage = null;
        if (book.getTotalPages() != null && book.getTotalPages() > 0) {
            percentage = Math.round(
                    (book.getCurrentPage() * 10000.0)
                            / book.getTotalPages()) / 100.0;
        }


        var rereadStarts = timeline.stream()
                .filter(entry -> "CURRENTLY_READING".equals(entry.getNewStatus())
                        && ("COMPLETED".equals(entry.getPreviousStatus())
                            || "DNF".equals(entry.getPreviousStatus())))
                .map(BookReadingHistory::getChangedAt)
                .sorted()
                .toList();
        return new ReadingResponse(
                book.getId(),
                book.getTitle(),
                book.getReadingStatus(),
                book.getCurrentPage(),
                book.getTotalPages(),
                percentage,
                book.getStartedAt(),
                book.getCompletedAt(),
                book.getLastReadAt(),
                book.getDnfAt(),
                book.getDnfReason(),
                book.getDnfNotes(),
                rereadStarts,
                timeline.stream()
                        .filter(entry -> "COMPLETED".equals(entry.getNewStatus()))
                        .map(BookReadingHistory::getChangedAt)
                        .filter(time -> !rereadStarts.isEmpty()
                                && !time.isBefore(rereadStarts.get(0)))
                        .sorted()
                        .toList()
        );
    }
}
