package com.readingsanctuary.api.user;

import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.*;

import java.util.List;
import java.util.Optional;
import java.util.UUID;

import org.junit.jupiter.api.Test;

import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.book.repository.PendingBookUploadRepository;
import com.readingsanctuary.api.bookfile.entity.BookFile;
import com.readingsanctuary.api.bookfile.repository.BookFileRepository;
import com.readingsanctuary.api.user.entity.User;
import com.readingsanctuary.api.user.repository.UserRepository;
import com.readingsanctuary.api.user.service.AccountDeletionService;
import com.readingsanctuary.api.user.service.AccountStorageCleanup;

class AccountDeletionServiceTest {
    private final UserRepository users = mock(UserRepository.class);
    private final BookRepository books = mock(BookRepository.class);
    private final BookFileRepository files = mock(BookFileRepository.class);
    private final PendingBookUploadRepository pending = mock(PendingBookUploadRepository.class);
    private final AccountStorageCleanup cleanup = mock(AccountStorageCleanup.class);
    private final AccountDeletionService service =
            new AccountDeletionService(users, books, files, pending, cleanup);

    @Test
    void queuesOwnedFilesAndThenDeletesTheAccount() throws Exception {
        UUID userId = UUID.randomUUID();
        UUID bookId = UUID.randomUUID();
        User user = mock(User.class);
        Book book = mock(Book.class);
        BookFile file = mock(BookFile.class);
        when(users.lockBookImports(userId)).thenReturn(Optional.of(user));
        when(books.findAllByCreatedBy_Id(userId)).thenReturn(List.of(book));
        when(book.getId()).thenReturn(bookId);
        when(book.getCoverStorageKey()).thenReturn("cover.png");
        when(files.findAllByBook_Id(bookId)).thenReturn(List.of(file));
        when(file.getStorageKey()).thenReturn("library/book.epub");

        service.delete(userId);

        var order = inOrder(cleanup, users);
        order.verify(cleanup).enqueue(false, "library/book.epub");
        order.verify(cleanup).enqueue(true, "cover.png");
        order.verify(users).deleteAccountRow(userId);
        verify(pending).findAllByUser_Id(userId);
    }

    @Test
    void keepsTheAccountWhenCleanupCannotBeQueued() throws Exception {
        UUID userId = UUID.randomUUID();
        User user = mock(User.class);
        Book book = mock(Book.class);
        when(users.lockBookImports(userId)).thenReturn(Optional.of(user));
        when(books.findAllByCreatedBy_Id(userId)).thenReturn(List.of(book));
        when(book.getCoverStorageKey()).thenReturn("cover.png");
        doThrow(new IllegalStateException("test failure")).when(cleanup).enqueue(true, "cover.png");

        assertThatThrownBy(() -> service.delete(userId))
                .isInstanceOf(IllegalStateException.class)
                .hasMessageContaining("test failure");
        verify(users, never()).deleteAccountRow(userId);
    }
}
