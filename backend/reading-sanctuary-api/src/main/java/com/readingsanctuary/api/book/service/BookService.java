package com.readingsanctuary.api.book.service;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.book.dto.BookResponse;
import com.readingsanctuary.api.book.dto.CreateBookRequest;
import com.readingsanctuary.api.book.dto.UpdateBookRequest;
import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.enums.ReadingStatus;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.bookfile.entity.BookFile;
import com.readingsanctuary.api.bookfile.repository.BookFileRepository;
import com.readingsanctuary.api.bookfile.service.LocalFileStorageService;
import com.readingsanctuary.api.bookmetadata.author.entity.Author;
import com.readingsanctuary.api.bookmetadata.author.repository.AuthorRepository;
import com.readingsanctuary.api.bookmetadata.cover.service.BookCoverService;
import com.readingsanctuary.api.sync.service.SyncChangePublisher;
import com.readingsanctuary.api.user.entity.User;
import com.readingsanctuary.api.user.repository.UserRepository;

@Service
public class BookService {

    @Autowired
    private com.readingsanctuary.api.bookreading.service.BookReadingService libraryReadingService;

    public record LibraryBookResponse(
            BookResponse book,
            com.readingsanctuary.api.bookreading.dto.ReadingResponse reading,
            List<com.readingsanctuary.api.bookfile.dto.BookFileResponse> files
    ) {}

    @Transactional(readOnly = true)
    public List<LibraryBookResponse> getLibrary(UUID userId) {
        var books = bookRepository.findAllByCreatedBy_IdAndReadingStatusNot(
                userId, ReadingStatus.DELETED);

        var reading = libraryReadingService.getLibraryReading(userId, books);

        var files = bookFileRepository.findAllForLibrary(userId)
                .stream()
                .collect(java.util.stream.Collectors.groupingBy(
                        file -> file.getBook().getId()));

        return books.stream().map(book -> new LibraryBookResponse(
                mapToResponse(book),
                reading.get(book.getId()),
                files.getOrDefault(book.getId(), List.of())
                        .stream()
                        .map(file -> new com.readingsanctuary.api.bookfile.dto.BookFileResponse(
                                file.getId(),
                                file.getFileName(),
                                file.getFileFormat(),
                                file.getFileSizeBytes(),
                                file.getChecksum(),
                                file.getUploadedAt(),
                                file.getDurationSeconds()))
                        .toList()
        )).toList();
    }
    @Autowired
    private com.readingsanctuary.api.user.service.AccountStorageCleanup attachmentCleanup;

    @Autowired(required = false)
    private com.readingsanctuary.api.sync.repository.SyncChangeRepository syncChanges;

    @Autowired(required = false)
    private com.readingsanctuary.api.notification.service.NotificationTriggerService notificationTriggerService;

    @Transactional(readOnly = true)
    public java.util.Map<String, Object> getDeletionState(UUID userId, UUID bookId) {
        var book = bookRepository.findByIdAndCreatedBy_Id(bookId, userId);
        if (book.isPresent()) {
            var deletedAt = book.get().getDeletedAt();
            return deletedAt == null ? java.util.Map.of("state", "active")
                    : java.util.Map.of("state", "trash", "deletedAt", deletedAt);
        }
        var latest = syncChanges.findLatestChange(userId, "BOOK", bookId.toString(),
                PageRequest.of(0, 1));
        if (!latest.isEmpty() && "DELETE".equals(latest.get(0).getOperation())) {
            return java.util.Map.of("state", "purged");
        }
        return java.util.Map.of("state", "unknown");
    }

    @org.springframework.scheduling.annotation.Scheduled(fixedDelay = 300_000)
    @Transactional
    public void purgeExpiredTrash() {
        var cutoff = OffsetDateTime.now().minusDays(30);
        for (var book : bookRepository.findTop50ByReadingStatusAndDeletedAtBeforeOrderByDeletedAt(
                ReadingStatus.DELETED, cutoff)) {
            permanentlyDeleteBook(book.getId(), book.getCreatedBy().getId());
        }
    }


    private final BookRepository bookRepository;
    private final UserRepository userRepository;
    private final SyncChangePublisher changePublisher;
    private final BookFileRepository bookFileRepository;
    private final BookStorageService bookStorageService;
    private final LocalFileStorageService localStorageService;
    private final BookCoverService bookCoverService;
    private final AuthorRepository authorRepository;

    public BookService(
            BookRepository bookRepository,
            UserRepository userRepository) {
        this(bookRepository, userRepository, null, null, null, null, null, null);
    }

    public BookService(
            BookRepository bookRepository,
            UserRepository userRepository,
            SyncChangePublisher changePublisher) {
        this(bookRepository, userRepository, changePublisher, null, null, null, null, null);
    }

    @Autowired
    public BookService(
            BookRepository bookRepository,
            UserRepository userRepository,
            @Autowired(required = false) SyncChangePublisher changePublisher,
            @Autowired(required = false) BookFileRepository bookFileRepository,
            @Autowired(required = false) BookStorageService bookStorageService,
            @Autowired(required = false) LocalFileStorageService localStorageService,
            @Autowired(required = false) BookCoverService bookCoverService, AuthorRepository authorRepository) {
        this.bookRepository = bookRepository;
        this.userRepository = userRepository;
        this.changePublisher = changePublisher;
        this.bookFileRepository = bookFileRepository;
        this.bookStorageService = bookStorageService;
        this.localStorageService = localStorageService;
        this.bookCoverService = bookCoverService;
        this.authorRepository = authorRepository;
    }

    // Create a new book
    @Transactional
    public BookResponse createBook(CreateBookRequest request, UUID userId) {

        User user = userRepository.findById(userId)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND, "User not found"));

        Book book = new Book();
        book.setTitle(request.title().trim());
        book.setDescription(request.description());
        book.setLanguage(request.language());
        book.setPublisher(request.publisher());
        if (authorRepository != null && request.author() != null && !request.author().isBlank()) {
            String name = request.author().trim();
            Author author = authorRepository.findByNameIgnoreCase(name).orElseGet(() -> {
                Author fresh = new Author();
                fresh.setName(name);
                return authorRepository.save(fresh);
            });
            book.getAuthors().add(author);
        }
        book.setPublicationDate(request.publicationDate());
        book.setIsbn(request.isbn());
        if (BookEditionDiscoveryService.isOpenLibraryEdition(request.catalogueEditionId())) {
            book.setCatalogueEditionId(request.catalogueEditionId());
            book.setOriginalCoverReferenceUrl(BookEditionDiscoveryService.coverForEdition(request.catalogueEditionId()));
        }
        if (request.rating() != null) {
            book.setRating(request.rating());
        }
        if (request.ratingOutOf100() != null) {
            book.setRatingOutOf100(request.ratingOutOf100());
        }
        if (request.spiceRating() != null) {
            book.setSpiceRating(request.spiceRating());
        }
        if (request.mood() != null) {
            book.setMood(request.mood());
        }
        if (request.recommendation() != null) {
            book.setRecommendation(request.recommendation());
        }
        if (request.purchasePrice() != null) {
            book.setPurchasePrice(request.purchasePrice());
        }
        if (request.currency() != null) {
            book.setCurrency(request.currency());
        }
        if (request.acquisitionMethod() != null) {
            book.setAcquisitionMethod(request.acquisitionMethod());
        }
        if (request.purchaseDate() != null) {
            book.setPurchaseDate(request.purchaseDate());
        }
        if (request.tropes() != null) {
            book.setTropes(request.tropes());
        }
        ReadingStatus previousStatus = book.getReadingStatus();
        if (request.readingStatus() != null) {
            try {
                book.setReadingStatus(ReadingStatus.valueOf(request.readingStatus().toUpperCase()));
            } catch (Exception ignored) {}
        }
        if (request.currentPage() != null) {
            book.setCurrentPage(request.currentPage());
        }
        if (request.totalPages() != null) {
            if (request.totalPages() < 0) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Total pages must not be negative");
            }
            book.setTotalPages(request.totalPages() == 0 ? null : request.totalPages());
        }
        book.setAudioDurationSeconds(request.audioDurationSeconds());
        if (request.startedAt() != null) {
            book.setStartedAt(request.startedAt());
        }
        if (request.completedAt() != null) {
            book.setCompletedAt(request.completedAt());
        }
        book.setCreatedBy(user);

        Book savedBook = bookRepository.save(book);
        if (notificationTriggerService != null && savedBook.getReadingStatus() == ReadingStatus.COMPLETED) {
            try {
                notificationTriggerService.onBookCompleted(userId, savedBook);
            } catch (Exception ignored) {}
        }
        BookResponse response = mapToResponse(savedBook);
        if (changePublisher != null) {
            changePublisher.publishCreate(userId, "BOOK", savedBook.getId().toString(), 1L, response);
        }
        return response;
    }

    // Get all active books belonging to the authenticated user (excludes DELETED)
    @Transactional(readOnly = true)
    public List<BookResponse> getAllBooks(UUID userId) {

        return bookRepository.findAllByCreatedBy_IdAndReadingStatusNot(userId, ReadingStatus.DELETED)
                .stream()
                .map(this::mapToResponse)
                .toList();
    }

    // Get paginated active books for large libraries
    @Transactional(readOnly = true)
    public Page<BookResponse> getAllBooksPaged(UUID userId, int page, int size) {
        int safePage = Math.max(0, page);
        int safeSize = Math.min(Math.max(1, size), 200);
        PageRequest pageable = PageRequest.of(
                safePage,
                safeSize,
                Sort.by(Sort.Direction.DESC, "createdAt", "id")
        );
        return bookRepository
                .findAllByCreatedBy_IdAndReadingStatusNot(userId, ReadingStatus.DELETED, pageable)
                .map(this::mapToResponse);
    }

    // Get deleted books belonging to the authenticated user
    @Transactional(readOnly = true)
    public List<BookResponse> getDeletedBooks(UUID userId) {

        return bookRepository
                .findAllByCreatedBy_IdAndReadingStatus(
                        userId,
                        ReadingStatus.DELETED
                )
                .stream()
                .map(this::mapToResponse)
                .toList();
    }

    // Get one book belonging to the authenticated user
    @Transactional(readOnly = true)
    public BookResponse getBookById(UUID bookId, UUID userId) {

        Book book = findOwnedBook(bookId, userId);

        return mapToResponse(book);
    }

    @Transactional
    public void setFavorite(UUID bookId, UUID userId, boolean favorite) {
        Book book = findOwnedBook(bookId, userId);
        book.setFavorite(favorite);
    }

    // Update an existing book
    @Transactional
    public BookResponse updateBook(
            UUID bookId,
            UpdateBookRequest request,
            UUID userId) {

        Book book = findOwnedBook(bookId, userId);

        book.setTitle(request.title().trim());
        book.setDescription(request.description());
        book.setLanguage(request.language());
        book.setPublisher(request.publisher());
        if (request.series() != null) book.setSeries(request.series().isBlank() ? null : request.series().trim());
        book.setPublicationDate(request.publicationDate());
        book.setIsbn(request.isbn());
        if (request.rating() != null) {
            book.setRating(request.rating());
        }
        if (request.ratingOutOf100() != null) {
            book.setRatingOutOf100(request.ratingOutOf100());
        }
        if (request.spiceRating() != null) {
            book.setSpiceRating(request.spiceRating());
        }
        if (request.mood() != null) {
            book.setMood(request.mood());
        }
        if (request.recommendation() != null) {
            book.setRecommendation(request.recommendation());
        }
        if (request.purchasePrice() != null) {
            book.setPurchasePrice(request.purchasePrice());
        }
        if (request.currency() != null) {
            book.setCurrency(request.currency());
        }
        if (request.acquisitionMethod() != null) {
            book.setAcquisitionMethod(request.acquisitionMethod());
        }
        if (request.purchaseDate() != null) {
            book.setPurchaseDate(request.purchaseDate());
        }
        if (request.tropes() != null) {
            book.setTropes(request.tropes());
        }
        ReadingStatus previousStatus = book.getReadingStatus();
        if (request.readingStatus() != null) {
            try {
                book.setReadingStatus(ReadingStatus.valueOf(request.readingStatus().toUpperCase()));
            } catch (Exception ignored) {}
        }
        if (request.currentPage() != null) {
            book.setCurrentPage(request.currentPage());
        }
        if (request.totalPages() != null) {
            if (request.totalPages() < 0) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Total pages must not be negative");
            }
            book.setTotalPages(request.totalPages() == 0 ? null : request.totalPages());
        }
        if (request.startedAt() != null) {
            book.setStartedAt(request.startedAt());
        }
        if (request.completedAt() != null) {
            book.setCompletedAt(request.completedAt());
        }

        Book updatedBook = bookRepository.save(book);
        if (notificationTriggerService != null
                && previousStatus != ReadingStatus.COMPLETED
                && updatedBook.getReadingStatus() == ReadingStatus.COMPLETED) {
            try {
                notificationTriggerService.onBookCompleted(userId, updatedBook);
            } catch (Exception ignored) {}
        }
        BookResponse response = mapToResponse(updatedBook);
        if (changePublisher != null) {
            changePublisher.publishUpdate(userId, "BOOK", updatedBook.getId().toString(), 2L, response);
        }
        return response;
    }

    // Soft delete a book (move to Deleted)
    @Transactional
    public void deleteBook(UUID bookId, UUID userId) {

        Book book = findOwnedBook(bookId, userId);

        if (book.getReadingStatus() == ReadingStatus.DELETED) {
            return;
        }

        book.setPreviousReadingStatus(book.getReadingStatus());
        book.setReadingStatus(ReadingStatus.DELETED);
        book.setDeletedAt(OffsetDateTime.now());

        bookRepository.save(book);

        if (changePublisher != null) {
            changePublisher.publishUpdate(userId, "BOOK", bookId.toString(), 2L, mapToResponse(book));
        }
    }

    // Restore a book from Deleted back to its previous status
    @Transactional
    public void restoreBook(UUID bookId, UUID userId) {

        Book book = findOwnedBook(bookId, userId);
        if (book.getDeletedAt() != null
                && !book.getDeletedAt().isAfter(OffsetDateTime.now().minusDays(30))) {
            throw new ResponseStatusException(HttpStatus.GONE, "The 30-day restore window has ended");
        }

        if (book.getReadingStatus() != ReadingStatus.DELETED) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "Book is not in Deleted"
            );
        }

        ReadingStatus previous = book.getPreviousReadingStatus();

        if (previous == null || previous == ReadingStatus.DELETED) {
            previous = ReadingStatus.TO_READ;
        }

        book.setReadingStatus(previous);
        book.setPreviousReadingStatus(null);
        book.setDeletedAt(null);

        bookRepository.save(book);

        if (changePublisher != null) {
            changePublisher.publishUpdate(userId, "BOOK", bookId.toString(), 2L, mapToResponse(book));
        }
    }

    // Permanently delete a book and its physical files & cover
    @Transactional
    public void permanentlyDeleteBook(UUID bookId, UUID userId) {

        Book book = findOwnedBook(bookId, userId);

        if (book.getReadingStatus() != ReadingStatus.DELETED) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "Move the book to Deleted first"
            );
        }

        List<String> storageKeys = List.of();
        if (bookFileRepository != null) {
            try {
                storageKeys = bookFileRepository.findAllByBook_Id(bookId)
                        .stream()
                        .map(BookFile::getStorageKey)
                        .filter(k -> k != null && !k.isBlank())
                        .toList();
            } catch (Exception ignored) {}
        }

        String coverStorageKey = book.getCoverStorageKey();

        bookRepository.delete(book);

        if (changePublisher != null) {
            changePublisher.publishDelete(userId, "BOOK", bookId.toString(), 3L);
        }

        if (attachmentCleanup != null) {
            for (String key : storageKeys) attachmentCleanup.enqueue(false, key);
            attachmentCleanup.enqueue(true, coverStorageKey);
            return;
        }

        // Clean up attached book format files
        if (bookStorageService != null) {
            for (String key : storageKeys) {
                try {
                    bookStorageService.delete(key);
                } catch (Exception ignored) {}
            }
        }

        // Clean up cover image
        if (localStorageService != null && coverStorageKey != null && !coverStorageKey.isBlank()) {
            try {
                localStorageService.delete(coverStorageKey);
            } catch (Exception ignored) {}
        }
    }

    // Verify that the book belongs to the authenticated user
    private Book findOwnedBook(UUID bookId, UUID userId) {

        return bookRepository.findByIdAndCreatedBy_Id(bookId, userId)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND, "Book not found"));
    }

    // Convert entity into response DTO
    private BookResponse mapToResponse(Book book) {
        boolean hasCover = book.getCoverStorageKey() != null && !book.getCoverStorageKey().isBlank();
        String coverUrl = hasCover ? "/api/v1/books/" + book.getId() + "/cover" : null;
        OffsetDateTime coverUpdatedAt = book.getCoverUpdatedAt();

        return new BookResponse(
                book.getId(),
                book.getTitle(),
                book.getDescription(),
                book.getLanguage(),
                book.getPublisher(),
                book.getPublicationDate(),
                book.getIsbn(),
                book.getCreatedAt(),
                book.getUpdatedAt(),
                book.getPreviousReadingStatus() != null ? book.getPreviousReadingStatus().name() : null,
                book.getDeletedAt(),
                book.getRating(),
                book.getRatingOutOf100(),
                book.getSpiceRating(),
                book.getMood(),
                book.getRecommendation(),
                book.getPurchasePrice(),
                book.getCurrency(),
                book.getAcquisitionMethod(),
                book.getPurchaseDate(),
                book.getTropes(),
                book.getReadingStatus() != null ? book.getReadingStatus().name() : null,
                book.getCurrentPage(),
                book.getTotalPages(),
                book.getStartedAt(),
                book.getCompletedAt(),
                hasCover,
                coverUrl,
                coverUpdatedAt,
                book.getSeries(),
                book.getAudioDurationSeconds(),
                book.getEditionAuthor(),
                book.getHistoricalImportKey(),
                book.getOriginalCoverReferenceUrl(),
                book.getCatalogueEditionId(),
                book.getFavorite()
        );
    }
}
