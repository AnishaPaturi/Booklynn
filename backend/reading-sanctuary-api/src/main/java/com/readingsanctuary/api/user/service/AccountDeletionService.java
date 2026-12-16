package com.readingsanctuary.api.user.service;

import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.book.repository.PendingBookUploadRepository;
import com.readingsanctuary.api.bookfile.repository.BookFileRepository;
import com.readingsanctuary.api.user.repository.UserRepository;

@Service
public class AccountDeletionService {
    private final UserRepository users;
    private final BookRepository books;
    private final BookFileRepository files;
    private final PendingBookUploadRepository pendingUploads;
    private final AccountStorageCleanup cleanup;

    public AccountDeletionService(UserRepository users, BookRepository books,
            BookFileRepository files, PendingBookUploadRepository pendingUploads,
            AccountStorageCleanup cleanup) {
        this.users = users;
        this.books = books;
        this.files = files;
        this.pendingUploads = pendingUploads;
        this.cleanup = cleanup;
    }

    @Transactional
    public void delete(UUID userId) {
        users.lockBookImports(userId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Account not found"));
        for (var book : books.findAllByCreatedBy_Id(userId)) {
            for (var file : files.findAllByBook_Id(book.getId())) {
                cleanup.enqueue(false, file.getStorageKey());
            }
            cleanup.enqueue(true, book.getCoverStorageKey());
        }
        for (var upload : pendingUploads.findAllByUser_Id(userId)) {
            cleanup.enqueue(false, upload.getStorageKey());
        }
        // Use the database's foreign-key cascades after collecting storage keys.
        // Removing the managed User would leave loaded Book entities pointing to it during flush.
        users.deleteAccountRow(userId);
    }
}
