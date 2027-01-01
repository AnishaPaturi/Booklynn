package com.readingsanctuary.api.book.controller;

import java.util.List;
import java.util.UUID;

import org.springframework.data.domain.Page;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

import jakarta.validation.Valid;

import com.readingsanctuary.api.book.dto.BookResponse;
import com.readingsanctuary.api.book.dto.CreateBookRequest;
import com.readingsanctuary.api.book.dto.UpdateBookRequest;
import com.readingsanctuary.api.book.service.BookService;

@RestController
@RequestMapping("/api/v1/books")
public class BookController {

    @GetMapping(value = "/library", params = "!page")
    public ResponseEntity<List<BookService.LibraryBookResponse>> getLibrary(
            @AuthenticationPrincipal Jwt jwt) {

        UUID userId = UUID.fromString(jwt.getSubject());

        return ResponseEntity.ok(bookService.getLibrary(userId));
    }

    private final BookService bookService;

    public BookController(BookService bookService) {
        this.bookService = bookService;
    }

    // Create a book
    @PostMapping
    public ResponseEntity<BookResponse> createBook(
            @Valid @RequestBody CreateBookRequest request,
            @AuthenticationPrincipal Jwt jwt) {

        UUID userId = UUID.fromString(jwt.getSubject());

        BookResponse response = bookService.createBook(request, userId);

        return ResponseEntity.status(HttpStatus.CREATED).body(response);
    }

    // Get all active books
    @GetMapping
    public ResponseEntity<List<BookResponse>> getAllBooks(
            @AuthenticationPrincipal Jwt jwt) {

        UUID userId = UUID.fromString(jwt.getSubject());

        return ResponseEntity.ok(bookService.getAllBooks(userId));
    }

    // Get paginated active books for large libraries
    @GetMapping("/paged")
    public ResponseEntity<Page<BookResponse>> getAllBooksPaged(
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "50") int size,
            @AuthenticationPrincipal Jwt jwt) {

        UUID userId = UUID.fromString(jwt.getSubject());

        return ResponseEntity.ok(bookService.getAllBooksPaged(userId, page, size));
    }

    @org.springframework.beans.factory.annotation.Autowired
    private com.readingsanctuary.api.bookreading.service.BookReadingService libraryReading;

    @org.springframework.beans.factory.annotation.Autowired
    private com.readingsanctuary.api.bookfile.service.BookFileService libraryFiles;

    public record LibraryEntry(
            @com.fasterxml.jackson.annotation.JsonUnwrapped BookResponse book,
            com.readingsanctuary.api.bookreading.dto.ReadingResponse reading,
            List<com.readingsanctuary.api.bookfile.dto.BookFileResponse> files) {}

    @GetMapping(value = "/library", params = "page")
    @org.springframework.transaction.annotation.Transactional(readOnly = true)
    public ResponseEntity<Page<LibraryEntry>> getLibrary(
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "50") int size,
            @AuthenticationPrincipal Jwt jwt) {
        UUID userId = UUID.fromString(jwt.getSubject());
        var books = bookService.getAllBooksPaged(userId, page, size);
        var ids = books.getContent().stream().map(BookResponse::id).toList();
        var reading = libraryReading.getReadingForBooks(userId, ids);
        var files = libraryFiles.getFilesForBooks(userId, ids);
        return ResponseEntity.ok(books.map(book -> new LibraryEntry(
                book, reading.get(book.id()), files.getOrDefault(book.id(), List.of()))));
    }

    // Get Deleted books
    @GetMapping("/deleted")
    public ResponseEntity<List<BookResponse>> getDeletedBooks(
            @AuthenticationPrincipal Jwt jwt) {

        UUID userId = UUID.fromString(jwt.getSubject());

        return ResponseEntity.ok(
                bookService.getDeletedBooks(userId)
        );
    }

    @GetMapping("/{id}/deletion-state")
    public java.util.Map<String, Object> getDeletionState(
            @PathVariable UUID id, @AuthenticationPrincipal Jwt jwt) {
        return bookService.getDeletionState(UUID.fromString(jwt.getSubject()), id);
    }

    // Get a book by ID
    @GetMapping("/{id}")
    public ResponseEntity<BookResponse> getBookById(
            @PathVariable UUID id,
            @AuthenticationPrincipal Jwt jwt) {

        UUID userId = UUID.fromString(jwt.getSubject());

        return ResponseEntity.ok(
                bookService.getBookById(id, userId));
    }

    @PatchMapping("/{id}/favorite")
    public ResponseEntity<Void> setFavorite(
            @PathVariable UUID id,
            @Valid @RequestBody FavoriteRequest request,
            @AuthenticationPrincipal Jwt jwt) {
        bookService.setFavorite(id, UUID.fromString(jwt.getSubject()), request.favorite());
        return ResponseEntity.noContent().build();
    }

    public record FavoriteRequest(@jakarta.validation.constraints.NotNull Boolean favorite) {}

    // Update a book
    @PutMapping("/{id}")
    public ResponseEntity<BookResponse> updateBook(
            @PathVariable UUID id,
            @Valid @RequestBody UpdateBookRequest request,
            @AuthenticationPrincipal Jwt jwt) {

        UUID userId = UUID.fromString(jwt.getSubject());

        return ResponseEntity.ok(
                bookService.updateBook(id, request, userId));
    }

    // Move to Deleted (soft delete)
    @DeleteMapping("/{id}")
    public ResponseEntity<Void> deleteBook(
            @PathVariable UUID id,
            @AuthenticationPrincipal Jwt jwt) {

        UUID userId = UUID.fromString(jwt.getSubject());

        bookService.deleteBook(id, userId);

        return ResponseEntity.noContent().build();
    }

    // Restore a book
    @PostMapping("/{id}/restore")
    public ResponseEntity<Void> restoreBook(
            @PathVariable UUID id,
            @AuthenticationPrincipal Jwt jwt) {

        UUID userId = UUID.fromString(jwt.getSubject());

        bookService.restoreBook(id, userId);

        return ResponseEntity.noContent().build();
    }

    // Permanently delete
    @DeleteMapping("/{id}/permanent")
    public ResponseEntity<Void> permanentlyDeleteBook(
            @PathVariable UUID id,
            @AuthenticationPrincipal Jwt jwt) {

        UUID userId = UUID.fromString(jwt.getSubject());

        bookService.permanentlyDeleteBook(id, userId);

        return ResponseEntity.noContent().build();
    }
}
