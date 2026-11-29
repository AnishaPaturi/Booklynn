package com.readingsanctuary.api.user.service;

import java.io.IOException;

import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;

import com.readingsanctuary.api.book.service.BookStorageService;
import com.readingsanctuary.api.bookfile.service.LocalFileStorageService;

@Service
@EnableScheduling
public class AccountStorageCleanup {
    private final JdbcTemplate jdbc;
    private final BookStorageService books;
    private final LocalFileStorageService covers;

    public AccountStorageCleanup(JdbcTemplate jdbc, BookStorageService books, LocalFileStorageService covers) {
        this.jdbc = jdbc;
        this.books = books;
        this.covers = covers;
    }

    public void enqueue(boolean cover, String key) {
        if (key == null || key.isBlank()) return;
        jdbc.update("INSERT INTO account_storage_cleanup (is_cover, storage_key) VALUES (?, ?)", cover, key);
    }

    @Scheduled(fixedDelay = 60_000)
    public void removeQueuedFiles() {
        var entries = jdbc.query(
                "SELECT id, is_cover, storage_key FROM account_storage_cleanup "
                    + "WHERE next_attempt_at <= CURRENT_TIMESTAMP ORDER BY next_attempt_at, id LIMIT 500",
                (row, index) -> new Entry(row.getLong(1), row.getBoolean(2), row.getString(3)));
        for (var entry : entries) {
            try {
                if (entry.cover()) {
                    covers.delete(entry.key());
                } else {
                    books.deleteAccountFile(entry.key());
                }
                jdbc.update("DELETE FROM account_storage_cleanup WHERE id = ?", entry.id());
            } catch (IOException ex) {
                LoggerFactory.getLogger(AccountStorageCleanup.class)
                        .warn("Account file cleanup will retry for queue entry {}", entry.id(), ex);
                jdbc.update("UPDATE account_storage_cleanup SET next_attempt_at = "
                        + "CURRENT_TIMESTAMP + INTERVAL '5 minutes' WHERE id = ?", entry.id());
            }
        }
    }

    private record Entry(long id, boolean cover, String key) {}
}
