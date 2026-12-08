package com.readingsanctuary.api.storage.service;

import java.io.IOException;
import java.io.InputStream;
import java.io.ByteArrayInputStream;
import java.util.List;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.core.io.AbstractResource;
import org.springframework.core.io.Resource;

@Service
public class DatabaseBookStorage {
    private static final int CHUNK_SIZE = 1024 * 1024;
    private final JdbcTemplate jdbc;
    private final TransactionTemplate tx;

    public DatabaseBookStorage(JdbcTemplate jdbc, PlatformTransactionManager manager) {
        this.jdbc = jdbc;
        this.tx = new TransactionTemplate(manager);
    }

    public void put(String key, InputStream input) throws IOException {
        try {
            tx.executeWithoutResult(status -> {
                jdbc.update("DELETE FROM book_binary_objects WHERE storage_key = ?", key);
                jdbc.update("INSERT INTO book_binary_objects(storage_key, content_length) VALUES (?, 0)", key);
                long length = 0;
                int index = 0;
                try {
                    byte[] bytes;
                    while ((bytes = input.readNBytes(CHUNK_SIZE)).length != 0) {
                        jdbc.update("INSERT INTO book_binary_chunks(storage_key, chunk_index, content) VALUES (?, ?, ?)", key, index++, bytes);
                        length += bytes.length;
                    }
                } catch (IOException e) {
                    throw new java.io.UncheckedIOException(e);
                }
                jdbc.update("UPDATE book_binary_objects SET content_length = ? WHERE storage_key = ?", length, key);
            });
        } catch (java.io.UncheckedIOException e) {
            throw e.getCause();
        }
    }

    public Resource migrateLegacy(String key, Resource legacy) throws IOException {
        Resource existing = find(key);
        if (existing != null) return existing;
        try (InputStream input = legacy.getInputStream()) {
            put(key, input);
        }
        return find(key);
    }

    public void move(String source, String target) throws IOException {
        Integer changed = tx.execute(status -> jdbc.update(
            "UPDATE book_binary_objects SET storage_key = ? WHERE storage_key = ?", target, source));
        if (changed == null || changed != 1) throw new IOException("Missing source object");
    }

    public void cleanExpiredPending(long maxAgeMillis) {
        jdbc.update("DELETE FROM book_binary_objects WHERE storage_key LIKE 'pending/%' AND created_at < ?", java.sql.Timestamp.from(java.time.Instant.now().minusMillis(maxAgeMillis)));
    }

    public void delete(String key) {
        jdbc.update("DELETE FROM book_binary_objects WHERE storage_key = ?", key);
    }

    public Resource find(String key) {
        List<Long> sizes = jdbc.query("SELECT content_length FROM book_binary_objects WHERE storage_key = ?",
            (rs, row) -> rs.getLong(1), key);
        if (sizes.isEmpty()) return null;
        long length = sizes.getFirst();
        return new AbstractResource() {
            @Override public String getDescription() { return "Database book object"; }
            @Override public String getFilename() { return key.substring(key.lastIndexOf('/') + 1); }
            @Override public boolean exists() { return true; }
            @Override public long contentLength() { return length; }
            @Override public InputStream getInputStream() {
                return new InputStream() {
                    private int index;
                    private long remaining = length;
                    private ByteArrayInputStream chunk = new ByteArrayInputStream(new byte[0]);
                    private boolean closed;
                    private boolean ensureChunk() throws IOException {
                        if (closed) throw new IOException("Stream closed");
                        if (remaining == 0) return false;
                        if (chunk.available() == 0) {
                            List<byte[]> rows = jdbc.query(
                                "SELECT content FROM book_binary_chunks WHERE storage_key = ? AND chunk_index = ?",
                                (rs, row) -> rs.getBytes(1), key, index++);
                            if (rows.isEmpty() || rows.getFirst().length == 0)
                                throw new IOException("Missing database book chunk");
                            chunk = new ByteArrayInputStream(rows.getFirst());
                        }
                        return true;
                    }
                    @Override public int read() throws IOException {
                        if (!ensureChunk()) return -1;
                        remaining--;
                        return chunk.read();
                    }
                    @Override public int read(byte[] b, int off, int len) throws IOException {
                        java.util.Objects.checkFromIndexSize(off, len, b.length);
                        if (len == 0) return 0;
                        if (!ensureChunk()) return -1;
                        int n = chunk.read(b, off, (int)Math.min(len, remaining));
                        remaining -= n;
                        return n;
                    }
                    @Override public void close() { closed = true; }
                };
            }
        };
    }
}
