package com.readingsanctuary.api.book.service;

import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Path;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.Base64;
import java.util.HexFormat;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.book.dto.BookResponse;
import com.readingsanctuary.api.book.dto.BookUploadResponse;
import com.readingsanctuary.api.book.dto.CheckDuplicatesRequest;
import com.readingsanctuary.api.book.dto.CheckDuplicatesResponse;
import com.readingsanctuary.api.book.dto.ConfirmBookRequest;
import com.readingsanctuary.api.book.dto.ReconcileUploadResponse;
import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.entity.PendingBookUpload;
import com.readingsanctuary.api.book.enums.ReadingStatus;
import com.readingsanctuary.api.book.extractor.ExtractedBookMetadata;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.book.repository.PendingBookUploadRepository;
import com.readingsanctuary.api.bookfile.entity.BookFile;
import com.readingsanctuary.api.bookfile.repository.BookFileRepository;
import com.readingsanctuary.api.bookfile.service.LocalFileStorageService;
import com.readingsanctuary.api.bookmetadata.author.entity.Author;
import com.readingsanctuary.api.bookmetadata.author.repository.AuthorRepository;
import com.readingsanctuary.api.bookmetadata.genre.entity.Genre;
import com.readingsanctuary.api.bookmetadata.genre.repository.GenreRepository;
import com.readingsanctuary.api.sync.service.SyncChangePublisher;
import com.readingsanctuary.api.user.entity.User;
import com.readingsanctuary.api.user.repository.UserRepository;

@Service
public class BookUploadService {


    private static final Logger log = LoggerFactory.getLogger(BookUploadService.class);

    @Autowired(required = false)
    private com.readingsanctuary.api.notification.service.NotificationTriggerService notificationTriggerService;

    private static final Set<String> SUPPORTED_FORMATS = Set.of("pdf", "epub", "docx", "txt", "mp3", "m4b", "m4a");
    private static final long MAX_FILE_SIZE = 2048L * 1024 * 1024; // 2 GB (2048 MB)
    private static final long MAX_COVER_SIZE = 5L * 1024 * 1024; // 5 MB

    private final UserRepository userRepository;
    private final BookRepository bookRepository;
    private final BookFileRepository fileRepository;
    private final PendingBookUploadRepository pendingRepository;
    private final AuthorRepository authorRepository;
    private final GenreRepository genreRepository;
    private final BookStorageService storageService;
    private final BookMetadataExtractionService extractionService;
    private final LocalFileStorageService localStorageService;
    private final SyncChangePublisher changePublisher;

    @Autowired(required = false)
    private com.readingsanctuary.api.bookshelf.service.BookshelfService bookshelfService;

    @Autowired
    public BookUploadService(
            UserRepository userRepository,
            BookRepository bookRepository,
            BookFileRepository fileRepository,
            PendingBookUploadRepository pendingRepository,
            AuthorRepository authorRepository,
            GenreRepository genreRepository,
            BookStorageService storageService,
            BookMetadataExtractionService extractionService,
            LocalFileStorageService localStorageService,
            @Autowired(required = false) SyncChangePublisher changePublisher) {

        this.userRepository = userRepository;
        this.bookRepository = bookRepository;
        this.fileRepository = fileRepository;
        this.pendingRepository = pendingRepository;
        this.authorRepository = authorRepository;
        this.genreRepository = genreRepository;
        this.storageService = storageService;
        this.extractionService = extractionService;
        this.localStorageService = localStorageService;
        this.changePublisher = changePublisher;
    }

    /**
     * Stage 1: Upload and extract metadata into a temporary session.
     */
    @Transactional
    public BookUploadResponse uploadAndExtract(MultipartFile file, UUID userId) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "User not found"));

        if (file == null || file.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "File is required and cannot be empty");
        }

        if (file.getSize() > MAX_FILE_SIZE) {
            throw new ResponseStatusException(HttpStatus.PAYLOAD_TOO_LARGE, "File size exceeds the 2 GB limit");
        }

        String originalName = file.getOriginalFilename();
        if (originalName == null || originalName.isBlank()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid file name");
        }

        String safeName = originalName.replace("\\", "/");
        safeName = safeName.substring(safeName.lastIndexOf('/') + 1);

        int dot = safeName.lastIndexOf('.');
        if (dot <= 0 || dot >= safeName.length() - 1) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Valid file extension is required");
        }

        String extension = safeName.substring(dot + 1).toLowerCase(Locale.ROOT);
        if (!SUPPORTED_FORMATS.contains(extension)) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Unsupported book format: ." + extension + ". Supported formats are PDF, EPUB, DOCX, TXT, M4A, MP3, and M4B."
            );
        }

        // Validate actual file signature (magic bytes) to prevent renamed executables
        validateFileSignature(file, extension);

        String pendingKey = null;
        try {
            String checksum = calculateChecksum(file);

            // 1. Authoritative check: Prevent duplicate upload if file already exists in library
            Optional<BookFile> existingPermanent = fileRepository.findFirstByBook_CreatedBy_IdAndChecksum(userId, checksum);
            if (existingPermanent.isPresent()) {
                throw new ResponseStatusException(
                        HttpStatus.CONFLICT,
                        "This book file has already been imported into your library as \"" + existingPermanent.get().getBook().getTitle() + "\"."
                );
            }

            // Stage one is repeatable: a cancelled client or a lost HTTP response
            // can leave an otherwise valid upload waiting for review. Return that
            // same user's prepared metadata instead of blocking retries for 24h.
            Optional<PendingBookUpload> existingPending =
                    pendingRepository.findFirstByUser_IdAndChecksum(userId, checksum);
            if (existingPending.isPresent()) {
                PendingBookUpload pending = existingPending.get();
                if (pending.getExpiresAt().isAfter(OffsetDateTime.now())) {
                    return toUploadResponse(pending);
                }
                // Expired sessions should not block a new upload until the
                // scheduled cleanup job happens to run.
                storageService.delete(pending.getStorageKey());
                pendingRepository.delete(pending);
                pendingRepository.flush();
            }

            // Store file into pending storage
            pendingKey = storageService.storePending(file, extension);
            Path filePath = storageService.getPath(pendingKey);

            // Extract metadata using specialized extractor
            ExtractedBookMetadata metadata = extractionService.extractMetadata(
                    filePath.toFile(),
                    safeName,
                    extension
            );

            // Create pending upload record
            PendingBookUpload pending = new PendingBookUpload();
            pending.setUser(user);
            pending.setFileName(safeName);
            pending.setFileFormat(extension.toUpperCase(Locale.ROOT));
            pending.setStorageKey(pendingKey);
            pending.setFileSizeBytes(file.getSize());
            pending.setChecksum(checksum);
            pending.setTitle(metadata.title());
            pending.setAuthor(metadata.author());
            pending.setGenre(metadata.genre());
            pending.setDescription(metadata.description());
            pending.setIsbn(metadata.isbn());
            pending.setPages(metadata.pages());
            pending.setDurationSeconds(metadata.durationSeconds());
            pending.setLanguage(metadata.language() != null ? metadata.language() : "en");
            pending.setCoverBase64(metadata.coverBase64());
            pending.setSeries(metadata.series());
            pending.setCreatedAt(OffsetDateTime.now());
            pending.setExpiresAt(OffsetDateTime.now().plusHours(24));

            return toUploadResponse(pendingRepository.save(pending));

        } catch (DataIntegrityViolationException e) {
            if (pendingKey != null) {
                try {
                    storageService.delete(pendingKey);
                } catch (Exception ignored) {}
            }
            log.warn("Concurrent duplicate upload rejected by database constraint for user {} and file {}: {}", userId, safeName, e.getMessage());
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "An upload session for this file is already pending review in your library."
            );
        } catch (ResponseStatusException e) {
            if (pendingKey != null) {
                try {
                    storageService.delete(pendingKey);
                } catch (Exception ignored) {}
            }
            throw e;
        } catch (IOException | NoSuchAlgorithmException e) {
            if (pendingKey != null) {
                try {
                    storageService.delete(pendingKey);
                } catch (Exception ignored) {}
            }
            log.error("Failed to process uploaded book file: {}", e.getMessage(), e);
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Failed to process uploaded book file: " + e.getMessage());
        }
    }

    @Transactional(readOnly = true)
    public BookUploadResponse preparedUploadResponse(UUID userId, String uploadId) {
        PendingBookUpload pending = pendingRepository.findByIdAndUser_Id(UUID.fromString(uploadId), userId)
                .filter(value -> value.getExpiresAt().isAfter(OffsetDateTime.now()))
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Prepared upload not found"));
        return toUploadResponse(pending);
    }

    private BookUploadResponse toUploadResponse(PendingBookUpload pending) {
        return new BookUploadResponse(
                pending.getId().toString(),
                pending.getFileName(),
                pending.getFileFormat(),
                pending.getTitle(),
                pending.getAuthor(),
                pending.getGenre(),
                pending.getDescription(),
                pending.getIsbn(),
                pending.getPages(),
                pending.getDurationSeconds(),
                pending.getLanguage(),
                pending.getCoverBase64(),
                pending.getChecksum());
    }

    /**
     * Direct Upload & Save: Immediately persists book, file, and associates with shelf if provided.
     */
    @Transactional
    public BookResponse directUploadAndSave(
            MultipartFile file,
            String title,
            String author,
            String readingStatus,
            UUID shelfId,
            UUID userId) {

        User user = userRepository.findById(userId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "User not found"));

        if (file == null || file.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "File is required and cannot be empty");
        }

        if (file.getSize() > MAX_FILE_SIZE) {
            throw new ResponseStatusException(HttpStatus.PAYLOAD_TOO_LARGE, "File size exceeds the 2 GB limit");
        }

        String originalName = file.getOriginalFilename();
        if (originalName == null || originalName.isBlank()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid file name");
        }

        String safeName = originalName.replace("\\", "/");
        safeName = safeName.substring(safeName.lastIndexOf('/') + 1);

        int dot = safeName.lastIndexOf('.');
        if (dot <= 0 || dot >= safeName.length() - 1) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Valid file extension is required");
        }

        String extension = safeName.substring(dot + 1).toLowerCase(Locale.ROOT);
        if (!SUPPORTED_FORMATS.contains(extension)) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Unsupported book format: ." + extension + ". Supported formats are PDF, EPUB, DOCX, TXT, M4A, MP3, and M4B."
            );
        }

        validateFileSignature(file, extension);

        String pendingKey = null;
        String permanentKey = null;
        try {
            String checksum = calculateChecksum(file);

            var knownFile = fileRepository.findFirstByBook_CreatedBy_IdAndChecksum(userId, checksum);
            if (knownFile.isPresent() && !isDeleted(knownFile.get().getBook())) {
                throw activeFileConflict(knownFile.get());
            }

            // Store file into pending storage
            pendingKey = storageService.storePending(file, extension);
            Path filePath = storageService.getPath(pendingKey);

            // Extract metadata using specialized extractor
            ExtractedBookMetadata metadata = extractionService.extractMetadata(
                    filePath.toFile(),
                    safeName,
                    extension
            );

            String preferredTitle = (title != null && !title.isBlank()) ? title.trim() : metadata.title();
            String finalTitle = preferredTitle == null || preferredTitle.isBlank() ? safeName : preferredTitle;
            String finalAuthor = (author != null && !author.isBlank()) ? author.trim() : metadata.author();
            String format = extension.toUpperCase(Locale.ROOT);
            userRepository.lockBookImports(userId);
            Book book = findEdition(userId, finalTitle, finalAuthor, metadata.isbn(), format)
                    .orElse(null);
            Optional<BookFile> existingFile = fileRepository.findFirstByBook_CreatedBy_IdAndChecksum(userId, checksum);
            if (existingFile.isPresent()) {
                BookFile duplicate = existingFile.get();
                Book previousBook = duplicate.getBook();
                if (!isDeleted(previousBook)) {
                    throw activeFileConflict(duplicate);
                }
                if (book == null || !format.equalsIgnoreCase(duplicate.getFileFormat())) {
                    throw new ResponseStatusException(HttpStatus.CONFLICT,
                            "This " + format + " file is in Deleted Books under " + previousBook.getTitle()
                                    + ". Restore that entry to access it.");
                }
                requireMissingFormat(book, format);
                storageService.delete(pendingKey);
                pendingKey = null;
                fillMissingEditionMetadata(book, metadata.coverBase64(), metadata.pages(), format);
                duplicate.setBook(book);
                fileRepository.save(duplicate);
                if (changePublisher != null) {
                    changePublisher.publishUpdate(userId, "BOOK", book.getId().toString(), 2L, toBookResponse(book));
                }
                return toBookResponse(book);
            }
            boolean attaching = book != null;
            if (attaching) {
                requireMissingFormat(book, format);
            }

            permanentKey = storageService.promoteToPermanent(pendingKey);
            pendingKey = null;
            if (attaching) {
                fillMissingEditionMetadata(book, metadata.coverBase64(), metadata.pages(), format);
            } else {
                book = new Book();
                book.setCreatedBy(user);
                book.setTitle(finalTitle);
                book.setDescription(metadata.description());
                book.setLanguage(metadata.language() != null ? metadata.language() : "en");
                book.setIsbn(metadata.isbn());
                book.setSeries(metadata.series());
                if (metadata.pages() != null && metadata.pages() > 0) {
                    book.setTotalPages(metadata.pages());
                }
                book.setReadingStatus(mapReadingStatus(readingStatus));

                // Link author if present
                if (finalAuthor != null && !finalAuthor.isBlank()) {
                    book.setPublisher(finalAuthor);
                    Author authorEntity = authorRepository.findByNameIgnoreCase(finalAuthor)
                            .orElseGet(() -> {
                                Author a = new Author();
                                a.setName(finalAuthor);
                                return authorRepository.save(a);
                            });
                    book.getAuthors().add(authorEntity);
                }

                // Link genre if present
                if (metadata.genre() != null && !metadata.genre().isBlank()) {
                    String genreName = metadata.genre().trim();
                    Genre genre = genreRepository.findByNameIgnoreCase(genreName)
                            .orElseGet(() -> {
                                Genre g = new Genre();
                                g.setName(genreName);
                                return genreRepository.save(g);
                            });
                    book.getGenres().add(genre);
                }

                // Process cover if extracted
                if (metadata.coverBase64() != null && !metadata.coverBase64().isBlank()) {
                    saveExtractedCover(book, metadata.coverBase64());
                }


            }
            book = bookRepository.save(book);

            // Create BookFile attachment record
            BookFile bookFile = new BookFile();
            bookFile.setBook(book);
            bookFile.setUser(user);
            bookFile.setFileName(safeName);
            bookFile.setFileFormat(extension.toUpperCase(Locale.ROOT));
            bookFile.setStorageKey(permanentKey);
            bookFile.setFileSizeBytes(file.getSize());
            bookFile.setChecksum(checksum);
            bookFile.setDurationSeconds(metadata.durationSeconds() != null ? Long.valueOf(metadata.durationSeconds()) : null);
        retainDuration(book, metadata.durationSeconds());
            bookFile.setStorageProvider("LOCAL");
            bookFile.setStorageStatus("LOCAL");

            fileRepository.save(bookFile);

            // Associate with requested shelf if provided
            if (shelfId != null && bookshelfService != null) {
                try {
                    bookshelfService.addBook(userId, shelfId, book.getId());
                } catch (Exception ex) {
                    log.warn("Could not associate imported book with shelf {}: {}", shelfId, ex.getMessage());
                }
            }

            if (changePublisher != null) {
                if (attaching) {
                    changePublisher.publishUpdate(userId, "BOOK", book.getId().toString(), 2L, toBookResponse(book));
                } else {
                    changePublisher.publishCreate(userId, "BOOK", book.getId().toString(), 1L, toBookResponse(book));
                }
            }

            if (notificationTriggerService != null) {
                try {
                    notificationTriggerService.onBookUploaded(userId, book.getId(), book.getTitle());
                } catch (Exception ex) {
                    log.debug("Upload notification skipped: {}", ex.getMessage());
                }
            }

            return toBookResponse(book);

        } catch (DataIntegrityViolationException e) {
            if (pendingKey != null) {
                try {
                    storageService.delete(pendingKey);
                } catch (Exception ignored) {}
            }
            if (permanentKey != null) {
                try {
                    storageService.delete(permanentKey);
                } catch (Exception ignored) {}
            }
            log.warn("Concurrent duplicate book file rejected by database constraint for user {} and file {}: {}", userId, safeName, e.getMessage());
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "This book file has already been imported into your library."
            );
        } catch (ResponseStatusException e) {
            if (pendingKey != null) {
                try {
                    storageService.delete(pendingKey);
                } catch (Exception ignored) {}
            }
            if (permanentKey != null) {
                try {
                    storageService.delete(permanentKey);
                } catch (Exception ignored) {}
            }
            throw e;
        } catch (IOException | NoSuchAlgorithmException e) {
            if (pendingKey != null) {
                try {
                    storageService.delete(pendingKey);
                } catch (Exception ignored) {}
            }
            if (permanentKey != null) {
                try {
                    storageService.delete(permanentKey);
                } catch (Exception ignored) {}
            }
            log.error("Failed to process uploaded book file: {}", e.getMessage(), e);
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Failed to process uploaded book file: " + e.getMessage());
        }
    }

    /**
     * Stage 2: Confirm edited details and persist permanent book & book_file.
     */
    @Transactional
    public BookResponse confirmBook(ConfirmBookRequest request, UUID userId) {
        UUID uploadId;
        try {
            uploadId = UUID.fromString(request.uploadId());
        } catch (IllegalArgumentException e) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid upload ID format");
        }

        PendingBookUpload pending = pendingRepository.findByIdAndUser_Id(uploadId, userId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Upload session not found or does not belong to you"));

        if (pending.getExpiresAt().isBefore(OffsetDateTime.now())) {
            storageService.delete(pending.getStorageKey());
            pendingRepository.delete(pending);
            throw new ResponseStatusException(HttpStatus.GONE, "Upload session has expired. Please re-upload your book.");
        }

        User user = pending.getUser();
        userRepository.lockBookImports(userId);
        Book book = request.existingBookId() == null
                ? findEdition(userId, request.title(), request.author() == null || request.author().isBlank()
                        ? pending.getAuthor() : request.author(), pending.getIsbn(), pending.getFileFormat())
                        .orElse(null)
                : bookRepository.findByIdAndCreatedBy_Id(request.existingBookId(), userId)
                        .filter(existing -> existing.getDeletedAt() == null)
                        .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Existing book not found"));
        boolean attaching = book != null;
        if (attaching) {
            requireMissingFormat(book, pending.getFileFormat());
            fillMissingEditionMetadata(book, pending.getCoverBase64(), pending.getPages(), pending.getFileFormat());
        } else {
            // Create a brand new Book record
            book = new Book();
            book.setCreatedBy(user);
            book.setTitle(request.title().trim());
            book.setDescription(request.description() != null ? request.description().trim() : pending.getDescription());
            book.setLanguage(pending.getLanguage() != null ? pending.getLanguage() : "en");
            book.setIsbn(pending.getIsbn());
            book.setSeries(pending.getSeries());

            if (request.pages() != null && request.pages() > 0) {
                book.setTotalPages(request.pages());
            } else if (pending.getPages() != null && pending.getPages() > 0) {
                book.setTotalPages(pending.getPages());
            }

            book.setReadingStatus(mapReadingStatus(request.readingStatus()));

            // Link author if present
            String authorName = request.author() != null && !request.author().isBlank()
                    ? request.author().trim()
                    : pending.getAuthor();

            if (authorName != null && !authorName.isBlank()) {
                book.setPublisher(authorName);
                Author author = authorRepository.findByNameIgnoreCase(authorName)
                        .orElseGet(() -> {
                            Author a = new Author();
                            a.setName(authorName);
                            return authorRepository.save(a);
                        });
                book.getAuthors().add(author);
            }

            // Link genre if present
            String genreName = request.genre() != null && !request.genre().isBlank()
                    ? request.genre().trim()
                    : pending.getGenre();

            if (genreName != null && !genreName.isBlank()) {
                Genre genre = genreRepository.findByNameIgnoreCase(genreName)
                        .orElseGet(() -> {
                            Genre g = new Genre();
                            g.setName(genreName);
                            return genreRepository.save(g);
                        });
                book.getGenres().add(genre);
            }

            // Process cover if extracted
            if (pending.getCoverBase64() != null && !pending.getCoverBase64().isBlank()) {
                saveExtractedCover(book, pending.getCoverBase64());
            }

            book = bookRepository.save(book);

        }

        // Authoritative duplicate check before permanent promotion
        if (pending.getChecksum() != null && !pending.getChecksum().isBlank()) {
            Optional<BookFile> existing = fileRepository.findFirstByBook_CreatedBy_IdAndChecksum(userId, pending.getChecksum());
            if (existing.isPresent()) {
                storageService.delete(pending.getStorageKey());
                pendingRepository.delete(pending);
                throw new ResponseStatusException(
                        HttpStatus.CONFLICT,
                        "This book file has already been imported into your library as \"" + existing.get().getBook().getTitle() + "\"."
                );
            }
        }

        // Promote pending file to permanent storage
        String permanentKey;
        try {
            permanentKey = storageService.promoteToPermanent(pending.getStorageKey());
        } catch (IOException e) {
            log.error("Failed to move pending file to permanent storage: {}", e.getMessage(), e);
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Failed to finalize book storage");
        }

        // Create BookFile attachment record
        BookFile bookFile = new BookFile();
        bookFile.setBook(book);
        bookFile.setUser(pending.getUser());
        bookFile.setFileName(pending.getFileName());
        bookFile.setFileFormat(pending.getFileFormat());
        bookFile.setStorageKey(permanentKey);
        bookFile.setFileSizeBytes(pending.getFileSizeBytes());
        bookFile.setChecksum(pending.getChecksum());
        bookFile.setDurationSeconds(pending.getDurationSeconds() != null ? Long.valueOf(pending.getDurationSeconds()) : null);
        retainDuration(book, pending.getDurationSeconds());
        bookFile.setStorageProvider("LOCAL");
        bookFile.setStorageStatus("LOCAL");

        try {
            fileRepository.save(bookFile);
        } catch (DataIntegrityViolationException e) {
            if (permanentKey != null) {
                try {
                    storageService.delete(permanentKey);
                } catch (Exception ignored) {}
            }
            try {
                pendingRepository.delete(pending);
            } catch (Exception ignored) {}
            log.warn("Concurrent duplicate confirmation rejected by database constraint for user {}: {}", userId, e.getMessage());
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "This book file has already been imported into your library."
            );
        }

        if (changePublisher != null) {
            if (attaching) {
                changePublisher.publishUpdate(userId, "BOOK", book.getId().toString(), 2L, toBookResponse(book));
            } else {
                changePublisher.publishCreate(userId, "BOOK", book.getId().toString(), 1L, toBookResponse(book));
            }
        }

        // Delete pending upload record
        pendingRepository.delete(pending);

        if (notificationTriggerService != null) {
            try {
                notificationTriggerService.onBookUploaded(userId, book.getId(), book.getTitle());
            } catch (Exception ex) {
                log.debug("Upload notification skipped: {}", ex.getMessage());
            }
        }

        return toBookResponse(book);
    }

    /**
     * Recover missing embedded artwork from an audio file already owned by this
     * account. This is an explicit operation, never an upload or cover override.
     * Remote/DB-backed audio is staged in a disposable file for parsers that seek.
     */
    @Transactional
    public BookResponse recoverAudioCover(UUID userId, UUID bookId, UUID fileId) {
        Book book = bookRepository.findByIdAndCreatedBy_Id(bookId, userId)
                .filter(b -> b.getDeletedAt() == null)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Book not found"));
        if (book.getCoverStorageKey() != null && !book.getCoverStorageKey().isBlank()) {
            return toBookResponse(book);
        }
        BookFile audio = fileRepository.findByIdAndBook_Id(fileId, bookId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Audio file not found"));
        String format = audio.getFileFormat() == null ? "" : audio.getFileFormat().toLowerCase(Locale.ROOT);
        if (!Set.of("mp3", "m4a", "m4b").contains(format)) {
            throw new ResponseStatusException(HttpStatus.UNSUPPORTED_MEDIA_TYPE, "Only audiobook files can supply audio artwork");
        }
        Path staging = null;
        try {
            // No unbounded byte[]: keep the original source in Booklynn storage.
            staging = java.nio.file.Files.createTempFile("booklynn-cover-recovery-", "." + format);
            try (InputStream in = storageService.load(audio.getStorageKey()).getInputStream();
                    var out = java.nio.file.Files.newOutputStream(staging)) {
                byte[] buffer = new byte[64 * 1024];
                long transferred = 0;
                int read;
                while ((read = in.read(buffer)) != -1) {
                    transferred += read;
                    if (transferred > MAX_FILE_SIZE) {
                        throw new ResponseStatusException(HttpStatus.PAYLOAD_TOO_LARGE, "Audio exceeds supported recovery size");
                    }
                    out.write(buffer, 0, read);
                }
            }
            ExtractedBookMetadata metadata = extractionService.extractMetadata(
                    staging.toFile(), audio.getFileName(), format);
            if (metadata.coverBase64() == null || metadata.coverBase64().isBlank()) {
                throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY,
                        "No embedded cover found in this audio file");
            }
            // Do not overwrite a pre-existing cover; saveExtractedCover validates
            // the MIME signature and 5 MB limit before touching persistent state.
            saveExtractedCover(book, metadata.coverBase64());
            if (book.getCoverStorageKey() == null || book.getCoverStorageKey().isBlank()) {
                throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY,
                        "Embedded artwork is not a supported image");
            }
            bookRepository.save(book);
            if (changePublisher != null) {
                changePublisher.publishUpdate(userId, "BOOK", bookId.toString(), 2L, toBookResponse(book));
            }
            return toBookResponse(book);
        } catch (IOException e) {
            log.warn("Audiobook cover recovery failed for book {}: {}", bookId, e.getMessage());
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Could not read stored audiobook");
        } finally {
            if (staging != null) {
                try {
                    java.nio.file.Files.deleteIfExists(staging);
                } catch (IOException ignored) {
                    log.warn("Temporary audiobook recovery file cleanup failed");
                }
            }
        }
    }

    private void saveExtractedCover(Book book, String coverBase64) {
        if (coverBase64 == null || coverBase64.isBlank()) {
            return;
        }

        try {
            String cleanData = coverBase64;
            String extension = "jpg";
            String contentType = "image/jpeg";

            if (coverBase64.startsWith("data:")) {
                int comma = coverBase64.indexOf(',');
                if (comma > 0) {
                    String meta = coverBase64.substring(5, comma).toLowerCase(Locale.ROOT);
                    cleanData = coverBase64.substring(comma + 1);
                    if (meta.contains("image/png")) {
                        extension = "png";
                        contentType = "image/png";
                    } else if (meta.contains("image/webp")) {
                        extension = "webp";
                        contentType = "image/webp";
                    } else if (meta.contains("image/jpeg") || meta.contains("image/jpg")) {
                        extension = "jpg";
                        contentType = "image/jpeg";
                    } else {
                        log.warn("Unsupported extracted cover mime-type: {}", meta);
                        return;
                    }
                }
            }

            byte[] bytes = Base64.getDecoder().decode(cleanData.trim());
            if (bytes.length == 0 || bytes.length > MAX_COVER_SIZE) {
                log.warn("Extracted cover rejected: invalid byte length {}", bytes.length);
                return;
            }

            // Validate image signature / magic bytes
            if (!isValidImageSignature(bytes, extension)) {
                log.warn("Extracted cover rejected: byte signature does not match {}", extension);
                return;
            }

            String oldStorageKey = book.getCoverStorageKey();
            String coverStorageKey = localStorageService.storeCoverBytes(bytes, extension);
            book.setCoverStorageKey(coverStorageKey);
            book.setCoverFileName("cover." + extension);
            book.setCoverContentType(contentType);
            book.setCoverUpdatedAt(OffsetDateTime.now());

            // Register transaction synchronization to guarantee storage safety
            if (org.springframework.transaction.support.TransactionSynchronizationManager.isSynchronizationActive()) {
                org.springframework.transaction.support.TransactionSynchronizationManager.registerSynchronization(
                        new org.springframework.transaction.support.TransactionSynchronization() {
                            @Override
                            public void afterCompletion(int status) {
                                if (status != org.springframework.transaction.support.TransactionSynchronization.STATUS_COMMITTED) {
                                    try {
                                        localStorageService.delete(coverStorageKey);
                                    } catch (IOException ignored) {}
                                }
                            }

                            @Override
                            public void afterCommit() {
                                if (oldStorageKey != null && !oldStorageKey.isBlank() && !oldStorageKey.equals(coverStorageKey)) {
                                    try {
                                        localStorageService.delete(oldStorageKey);
                                    } catch (IOException ignored) {
                                        log.warn("Could not delete superseded cover file: {}", oldStorageKey);
                                    }
                                }
                            }
                        }
                );
            } else {
                if (oldStorageKey != null && !oldStorageKey.isBlank() && !oldStorageKey.equals(coverStorageKey)) {
                    try {
                        localStorageService.delete(oldStorageKey);
                    } catch (IOException ignored) {
                        log.warn("Could not delete superseded cover file: {}", oldStorageKey);
                    }
                }
            }
        } catch (Exception e) {
            log.warn("Could not save extracted cover image: {}", e.getMessage());
        }
    }

    private boolean isValidImageSignature(byte[] bytes, String extension) {
        if (bytes == null || bytes.length < 4) return false;
        return switch (extension) {
            case "jpg", "jpeg" ->
                    bytes.length >= 3 &&
                    (bytes[0] & 0xFF) == 0xFF &&
                    (bytes[1] & 0xFF) == 0xD8 &&
                    (bytes[2] & 0xFF) == 0xFF;
            case "png" ->
                    bytes.length >= 8 &&
                    (bytes[0] & 0xFF) == 0x89 &&
                    bytes[1] == 0x50 &&
                    bytes[2] == 0x4E &&
                    bytes[3] == 0x47;
            case "webp" ->
                    bytes.length >= 12 &&
                    bytes[0] == 'R' && bytes[1] == 'I' && bytes[2] == 'F' && bytes[3] == 'F' &&
                    bytes[8] == 'W' && bytes[9] == 'E' && bytes[10] == 'B' && bytes[11] == 'P';
            default -> false;
        };
    }

    private void validateFileSignature(MultipartFile file, String extension) {
        try (InputStream in = file.getInputStream()) {
            byte[] header = new byte[12];
            int read = in.read(header);
            if ("txt".equals(extension) && read > 0) return;
            if (read < 4) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "File is corrupted or too small");
            }

            switch (extension) {
                case "pdf" -> {
                    // %PDF
                    if (header[0] != 0x25 || header[1] != 0x50 || header[2] != 0x44 || header[3] != 0x46) {
                        throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "File signature does not match PDF format");
                    }
                }
                case "epub", "docx" -> {
                    // PK\x03\x04
                    if (header[0] != 0x50 || header[1] != 0x4B || header[2] != 0x03 || header[3] != 0x04) {
                        throw new ResponseStatusException(
                                HttpStatus.BAD_REQUEST,
                                "File signature does not match " + extension.toUpperCase(Locale.ROOT) + " format"
                        );
                    }
                }
                case "mp3" -> {
                    // ID3 or MPEG frame sync (0xFF)
                    boolean isId3 = header[0] == 0x49 && header[1] == 0x44 && header[2] == 0x33;
                    boolean isMpeg = (header[0] & 0xFF) == 0xFF && ((header[1] & 0xE0) == 0xE0);
                    if (!isId3 && !isMpeg) {
                        throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "File signature does not match MP3 format");
                    }
                }
                case "m4b", "m4a" -> {
                    // MP4 container has 'ftyp' at offset 4
                    if (read >= 8) {
                        boolean isFtyp = header[4] == 'f' && header[5] == 't' && header[6] == 'y' && header[7] == 'p';
                        if (!isFtyp) {
                            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "File signature does not match M4B/MP4 format");
                        }
                    }
                }
            }
        } catch (IOException e) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Could not verify file integrity");
        }
    }

    private static String isbnKey(String value) {
        String code = editionKey(value);
        int sum = 0;
        if (code.matches("[0-9]{9}[0-9x]")) {
            for (int i = 0; i < 10; i++)
                sum += (10 - i) * (code.charAt(i) == 'x' ? 10 : code.charAt(i) - '0');
            if (sum % 11 == 0) return "978" + code.substring(0, 9);
        } else if (code.matches("97[89][0-9]{10}")) {
            for (int i = 0; i < 13; i++)
                sum += (i % 2 == 0 ? 1 : 3) * (code.charAt(i) - '0');
            if (sum % 10 == 0) return code.substring(0, 12);
        }
        return "";
    }

    private Optional<Book> findEdition(UUID userId, String title, String author, String isbn, String format) {
        String incoming = isbnKey(isbn);
        String titleKey = editionTitleKey(title);
        String authorKey = editionKey(author);
        if (titleKey.isEmpty() || authorKey.isEmpty() || authorKey.equals("unknownauthor")
                || authorKey.equals("unknown") || authorKey.equals("localfile")
                || authorKey.equals("anonymous") || authorKey.equals("variousauthors")) {
            return Optional.empty();
        }
        List<Book> matches = bookRepository.findAllByCreatedBy_Id(userId).stream()
                .filter(book -> !isDeleted(book) && editionTitleKey(book.getTitle()).equals(titleKey))
                .filter(book -> book.getAuthors().stream().anyMatch(candidate -> editionKey(candidate.getName()).equals(authorKey))
                        || (book.getAuthors().isEmpty() && editionKey(book.getPublisher()).equals(authorKey)))
                .filter(book -> incoming.isEmpty() || isbnKey(book.getIsbn()).isEmpty()
                        || incoming.equals(isbnKey(book.getIsbn())) || fileRepository.findAllByBook_Id(book.getId()).stream()
                        .noneMatch(f -> format.equalsIgnoreCase(f.getFileFormat())))
                .sorted(java.util.Comparator.comparing(Book::getId))
                .toList();
        if (matches.size() <= 1) return matches.stream().findFirst();
        if (!incoming.isEmpty()) {
            List<Book> exact = matches.stream().filter(b -> incoming.equals(isbnKey(b.getIsbn()))).toList();
            if (exact.size() == 1) return Optional.of(exact.get(0));
        }
        if (matches.stream().map(b -> isbnKey(b.getIsbn())).filter(k -> !k.isEmpty()).distinct().count() > 1)
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Choose which edition to attach this file to.");
        Book primary = null;
        int highestPriority = -1;
        for (Book match : matches) {
            int priority = editionPriority(match);
            if (priority > highestPriority) {
                primary = match;
                highestPriority = priority;
            }
        }
        return Optional.ofNullable(primary);
    }

    private ResponseStatusException activeFileConflict(BookFile file) {
        return new ResponseStatusException(HttpStatus.CONFLICT,
                "This file has already been imported into your library under " + file.getBook().getTitle()
                        + (file.getFileFormat() != null ? " (" + file.getFileFormat() + ")." : "."));
    }

    private static boolean isDeleted(Book book) {
        return book.getDeletedAt() != null || book.getReadingStatus() == ReadingStatus.DELETED;
    }

    private static String editionTitleKey(String title) {
        return title == null ? "" : editionKey(title
                .replaceFirst("(?i)\\s*[\\[(](unabridged|audiobook)[\\])]\\s*$", "")
                .replaceFirst("(?i)\\s+(?:ggl|vlbs\\d+)\\s*$", "")
                .strip());
    }

    private static String editionKey(String value) {
        return value == null ? "" : value.toLowerCase(Locale.ROOT).replaceAll("[^\\p{L}\\p{N}]", "");
    }

    private void requireMissingFormat(Book book, String format) {
        if ("mp3".equalsIgnoreCase(format) || "m4a".equalsIgnoreCase(format)
                || "m4b".equalsIgnoreCase(format)) return;
        if (fileRepository.findAllByBook_Id(book.getId()).stream()
                .anyMatch(file -> format.equalsIgnoreCase(file.getFileFormat()))) {
            throw new ResponseStatusException(HttpStatus.CONFLICT,
                    "\"" + book.getTitle() + "\" already has a " + format + " file in your library.");
        }
    }

    private void retainDuration(Book book, Integer duration) {
        if (duration != null && duration > 0) {
            long previous = book.getAudioDurationSeconds() == null ? 0 : book.getAudioDurationSeconds();
            book.setAudioDurationSeconds(Math.max(previous, duration));
        }
    }

    private static int formatPriority(String format) {
        if ("pdf".equalsIgnoreCase(format)) return 3;
        if ("epub".equalsIgnoreCase(format)) return 2;
        return 1;
    }

    private int editionPriority(Book book) {
        return fileRepository.findAllByBook_Id(book.getId()).stream()
                .mapToInt(file -> formatPriority(file.getFileFormat()))
                .max().orElse(0);
    }

    private void fillMissingEditionMetadata(Book book, String cover, Integer pages, String format) {
        if (cover != null && !cover.isBlank()
                && (book.getCoverStorageKey() == null || formatPriority(format) > editionPriority(book))) {
            saveExtractedCover(book, cover);
        }
        if (pages != null && pages > 0 && ("pdf".equalsIgnoreCase(format)
                || book.getTotalPages() == null || book.getTotalPages() <= 0)) {
            book.setTotalPages(pages);
            if (book.getCurrentPage() != null && book.getCurrentPage() > pages) {
                book.setCurrentPage(pages);
            }
        }
    }

    private String calculateChecksum(MultipartFile file) throws NoSuchAlgorithmException, IOException {
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        try (InputStream in = file.getInputStream()) {
            byte[] buf = new byte[8192];
            int n;
            while ((n = in.read(buf)) != -1) {
                digest.update(buf, 0, n);
            }
        }
        return HexFormat.of().formatHex(digest.digest());
    }

    private ReadingStatus mapReadingStatus(String status) {
        if (status == null || status.isBlank()) return ReadingStatus.TO_READ;
        String s = status.toUpperCase(Locale.ROOT);
        if (s.contains("CURRENTLY") || s.contains("READING")) return ReadingStatus.CURRENTLY_READING;
        if (s.contains("COMPLETED") || s.contains("DONE")) return ReadingStatus.COMPLETED;
        if (s.contains("DNF")) return ReadingStatus.DNF;
        return ReadingStatus.TO_READ;
    }

    private BookResponse toBookResponse(Book book) {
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

    /**
     * Batch check file fingerprints against user's library for duplicate prevention.
     */
    @Transactional(readOnly = true)
    public CheckDuplicatesResponse checkDuplicates(CheckDuplicatesRequest request, UUID userId) {
        if (request == null || request.files() == null || request.files().isEmpty()) {
            return new CheckDuplicatesResponse(List.of(), List.of());
        }

        Set<String> checksums = request.files().stream()
                .map(CheckDuplicatesRequest.FileCheckItem::checksum)
                .filter(c -> c != null && !c.isBlank())
                .collect(Collectors.toSet());

        if (checksums.isEmpty()) {
            return new CheckDuplicatesResponse(List.of(), List.of());
        }

        List<BookFile> matchingFiles = fileRepository.findAllByUserIdAndChecksumsInWithBook(userId, checksums);

        Map<String, BookFile> checksumToFileMap = matchingFiles.stream()
                .collect(Collectors.toMap(
                        BookFile::getChecksum,
                        bf -> bf,
                        (existing, replacement) -> existing
                ));

        List<CheckDuplicatesResponse.DuplicateMatch> matches = new ArrayList<>();
        for (CheckDuplicatesRequest.FileCheckItem item : request.files()) {
            if (item.checksum() != null && checksumToFileMap.containsKey(item.checksum())) {
                BookFile bf = checksumToFileMap.get(item.checksum());
                matches.add(new CheckDuplicatesResponse.DuplicateMatch(
                        item.clientRefId(),
                        item.checksum(),
                        bf.getBook().getId(),
                        bf.getBook().getTitle(),
                        bf.getFileFormat(),
                        bf.getFileName()
                ));
            }
        }

        List<String> existingChecksums = new ArrayList<>(checksumToFileMap.keySet());
        List<String> verifiedChecksums = new ArrayList<>(checksums);
        return new CheckDuplicatesResponse(matches, existingChecksums, verifiedChecksums);
    }

    /**
     * Reconcile client state after lost responses or network drops:
     * - Returns ALREADY_CONFIRMED if the file has already been saved to the user's library.
     * - Returns PENDING_CONFIRMATION if the pending upload session is still alive.
     * - Returns NOT_FOUND if neither exists.
     */
    @Transactional(readOnly = true)
    public ReconcileUploadResponse reconcileUpload(UUID userId, String checksum, String uploadId) {
        // 1. Check if book file already exists for this user with this checksum
        if (checksum != null && !checksum.isBlank()) {
            Optional<BookFile> existingFile = fileRepository.findByUserIdAndChecksumWithBook(userId, checksum);
            if (existingFile.isPresent()) {
                Book book = existingFile.get().getBook();
                return new ReconcileUploadResponse(
                        "ALREADY_CONFIRMED",
                        checksum,
                        null,
                        toBookResponse(book)
                );
            }
        }

        // 2. Check if pending upload exists for this uploadId
        if (uploadId != null && !uploadId.isBlank()) {
            try {
                UUID uid = UUID.fromString(uploadId);
                Optional<PendingBookUpload> pending = pendingRepository.findByIdAndUser_Id(uid, userId);
                if (pending.isPresent() && pending.get().getExpiresAt().isAfter(OffsetDateTime.now())) {
                    return new ReconcileUploadResponse(
                            "PENDING_CONFIRMATION",
                            pending.get().getChecksum(),
                            pending.get().getId().toString(),
                            null
                    );
                }
            } catch (IllegalArgumentException ignored) {}
        }

        // 3. Fallback check for pending upload by checksum
        if (checksum != null && !checksum.isBlank()) {
            Optional<PendingBookUpload> pendingByChecksum = pendingRepository.findFirstByUser_IdAndChecksum(userId, checksum);
            if (pendingByChecksum.isPresent()
                    && pendingByChecksum.get().getExpiresAt().isAfter(OffsetDateTime.now())) {
                return new ReconcileUploadResponse(
                        "PENDING_CONFIRMATION",
                        checksum,
                        pendingByChecksum.get().getId().toString(),
                        null
                );
            }
        }

        return new ReconcileUploadResponse(
                "NOT_FOUND",
                checksum,
                uploadId,
                null
        );
    }

    /**
     * Scheduled cleanup job: deletes expired pending records and files older than 24 hours.
     */
    @Scheduled(fixedDelay = 3600000)
    public void cleanupExpiredUploads() {
        try {
            OffsetDateTime now = OffsetDateTime.now();
            List<PendingBookUpload> expired = pendingRepository.findAllByExpiresAtBefore(now);
            for (PendingBookUpload p : expired) {
                storageService.delete(p.getStorageKey());
                pendingRepository.delete(p);
            }
            // Clean unreferenced files in pending/ older than 24 hours
            storageService.cleanExpiredPendingFiles(24L * 60 * 60 * 1000);
        } catch (Exception e) {
            log.error("Error running pending uploads cleanup: {}", e.getMessage());
        }
    }
}
