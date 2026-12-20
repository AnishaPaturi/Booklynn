package com.readingsanctuary.api.book.controller;

import java.util.Locale;
import java.util.UUID;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import com.readingsanctuary.api.book.dto.CreateBookRequest;
import com.readingsanctuary.api.book.dto.BookResponse;
import com.readingsanctuary.api.book.service.BookService;

@RestController
@RequestMapping("/api/v1/books/local-fingerprints")
public class LocalFingerprintController {
    private final JdbcTemplate db;
    private final BookService books;

    public LocalFingerprintController(JdbcTemplate db, BookService books) {
        this.db = db;
        this.books = books;
    }

    public record Registration(
        @NotNull @Pattern(regexp = "[a-fA-F0-9]{64}") String sha256,
        @Valid CreateBookRequest book,
        UUID existingBookId) {}

    @PostMapping
    @Transactional
    public BookResponse register(@AuthenticationPrincipal Jwt jwt,
                                 @Valid @RequestBody Registration request) {
        UUID owner = UUID.fromString(jwt.getSubject());
        String hash = request.sha256().toLowerCase(Locale.ROOT);
        db.queryForObject("select id from users where id=? for update", UUID.class, owner);
        var existing = db.queryForList("""
            select f.book_id, b.deleted_at from local_file_fingerprints f
            join books b on b.id=f.book_id and b.created_by=f.user_id
            where f.user_id=? and f.sha256=?
            """, owner, hash);
        if (!existing.isEmpty()) {
            var row = existing.get(0);
            if (row.get("deleted_at") != null) {
                throw new ResponseStatusException(HttpStatus.CONFLICT,
                    "Matching book is in Trash. Restore it before importing.");
            }
            UUID matchedId = (UUID) row.get("book_id");
            if (request.existingBookId() != null && !request.existingBookId().equals(matchedId)) {
                throw new ResponseStatusException(HttpStatus.CONFLICT,
                    "File already linked to another book");
            }
            return books.getBookById(matchedId, owner);
        }
        if (request.existingBookId() != null) {
            var target = db.queryForList(
                "select id from books where id=? and created_by=? and deleted_at is null",
                request.existingBookId(), owner);
            if (target.isEmpty()) {
                throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Active book not found");
            }
        } else if (request.book() == null) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Book metadata required");
        }
        BookResponse created = request.existingBookId() == null
            ? books.createBook(request.book(), owner)
            : books.getBookById(request.existingBookId(), owner);
        db.update("insert into local_file_fingerprints(user_id,book_id,sha256) values (?,?,?)",
                  owner, created.id(), hash);
        return created;
    }
}
