package com.readingsanctuary.api.bookfile.service;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.core.io.AbstractResource;
import org.springframework.core.io.Resource;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * Stores uploaded book and audio payloads directly in PostgreSQL (Neon) in
 * bounded 1 MiB chunks so files survive container restarts and work across devices.
 */
@Component
public class DatabaseFileStorage {

    static final int CHUNK_SIZE = 1024 * 1024;
    // Bound memory usage and network round trips to remote PostgreSQL.
    private static final int BATCH_CHUNKS = 8;
    private static final String INSERT_CHUNK =
            "INSERT INTO book_file_chunks (storage_key, chunk_index, content) VALUES (?, ?, ?)";

    private final JdbcTemplate database;

    @org.springframework.beans.factory.annotation.Value("${booklynn.storage.binary-uploads-enabled:false}")
    private boolean binaryUploadsEnabled;

    private void requireBinaryWritesEnabled() throws IOException {
        if (!binaryUploadsEnabled) {
            throw new IOException("Cloud binary storage is disabled. Keep files on the device.");
        }
    }


    @Autowired
    public DatabaseFileStorage(@Autowired(required = false) JdbcTemplate database) {
        this.database = database;
    }

    public boolean isAvailable() {
        return database != null;
    }

    @Transactional(rollbackFor = IOException.class)
    public void put(String key, Path path) throws IOException {
        requireBinaryWritesEnabled();
        requireDatabase();
        long size = Files.size(path);
        initializeAsset(key, size);
        var batch = new ArrayList<Object[]>(BATCH_CHUNKS);
        int chunkIndex = 0;
        long total = 0;
        try (InputStream in = Files.newInputStream(path)) {
            while (true) {
                byte[] chunk = in.readNBytes(CHUNK_SIZE);
                if (chunk.length == 0) break;
                total += chunk.length;
                if (total > size) throw new IOException("Book file changed while storing");
                batch.add(new Object[]{key, chunkIndex++, chunk});
                if (batch.size() == BATCH_CHUNKS) flushChunks(batch);
            }
            if (total != size) throw new IOException("Book file changed while storing");
            flushChunks(batch);
        }
    }

    @Transactional(rollbackFor = IOException.class)
    public void put(String key, byte[] bytes) throws IOException {
        requireBinaryWritesEnabled();
        requireDatabase();
        initializeAsset(key, bytes.length);
        var batch = new ArrayList<Object[]>(BATCH_CHUNKS);
        int chunkIndex = 0;
        for (int start = 0; start < bytes.length;) {
            int end = start + Math.min(CHUNK_SIZE, bytes.length - start);
            batch.add(new Object[]{key, chunkIndex++, Arrays.copyOfRange(bytes, start, end)});
            if (batch.size() == BATCH_CHUNKS) flushChunks(batch);
            start = end;
        }
        flushChunks(batch);
    }

    private void initializeAsset(String key, long size) {
        database.update("DELETE FROM book_file_assets WHERE storage_key = ?", key);
        database.update("INSERT INTO book_file_assets (storage_key, byte_size) VALUES (?, ?)", key, size);
    }

    private void flushChunks(List<Object[]> batch) {
        if (batch.isEmpty()) return;
        database.batchUpdate(INSERT_CHUNK, batch);
        batch.clear();
    }

    public boolean exists(String key) {
        if (database == null || key == null || key.isBlank()) return false;
        List<Integer> rows = database.query(
                "SELECT 1 FROM book_file_assets WHERE storage_key = ?",
                (rs, rowNum) -> 1,
                key);
        return !rows.isEmpty();
    }

    @Transactional(rollbackFor = IOException.class)
    public void move(String sourceKey, String targetKey) throws IOException {
        requireBinaryWritesEnabled();
        requireDatabase();
        if (sourceKey.equals(targetKey)) return;
        if (!exists(sourceKey)) {
            throw new IOException("Pending file not found in database storage: " + sourceKey);
        }
        database.update("DELETE FROM book_file_assets WHERE storage_key = ?", targetKey);
        database.update(
                "INSERT INTO book_file_assets (storage_key, byte_size) SELECT ?, byte_size FROM book_file_assets WHERE storage_key = ?",
                targetKey, sourceKey);
        // The target parent now exists. Move the existing child rows instead
        // of copying their bytea payloads into new rows. PostgreSQL can retain
        // unchanged TOAST values and avoids a second full write of the file.
        database.update(
                "UPDATE book_file_chunks SET storage_key = ? WHERE storage_key = ?",
                targetKey, sourceKey);
        database.update("DELETE FROM book_file_assets WHERE storage_key = ?", sourceKey);
    }

    public Resource find(String key) {
        if (database == null || key == null || key.isBlank()) return null;
        List<Long> sizes = database.query(
                "SELECT byte_size FROM book_file_assets WHERE storage_key = ?",
                (rs, rowNum) -> rs.getLong(1),
                key);
        if (sizes.isEmpty()) return null;
        long totalSize = sizes.getFirst();
        return new DatabaseFileResource(key, totalSize, 0L, totalSize);
    }

    public Resource findRange(String key, long start, long length) {
        if (database == null || key == null || key.isBlank()) return null;
        List<Long> sizes = database.query(
                "SELECT byte_size FROM book_file_assets WHERE storage_key = ?",
                (rs, rowNum) -> rs.getLong(1),
                key);
        if (sizes.isEmpty()) return null;
        long totalSize = sizes.getFirst();
        if (start < 0 || length < 0 || start + length > totalSize) {
            return null;
        }
        return new DatabaseFileResource(key, totalSize, start, length);
    }

    @Transactional
    public void delete(String key) {
        if (database == null || key == null || key.isBlank()) return;
        database.update("DELETE FROM book_file_assets WHERE storage_key = ?", key);
    }

    private void requireDatabase() throws IOException {
        if (database == null) {
            throw new IOException("Database storage is unavailable");
        }
    }

    public interface SliceableResource {
        Resource slice(long start, long length);
    }

    private final class DatabaseFileResource extends AbstractResource implements SliceableResource {
        private final String key;
        private final long totalSize;
        private final long rangeStart;
        private final long rangeLength;

        DatabaseFileResource(String key, long totalSize, long rangeStart, long rangeLength) {
            this.key = key;
            this.totalSize = totalSize;
            this.rangeStart = rangeStart;
            this.rangeLength = rangeLength;
        }

        @Override
        public Resource slice(long start, long length) {
            return new DatabaseFileResource(key, totalSize, start, length);
        }

        @Override
        public String getDescription() {
            return "Database stored book file [" + key + "]";
        }

        @Override
        public String getFilename() {
            int slash = key.lastIndexOf('/');
            return slash >= 0 ? key.substring(slash + 1) : key;
        }

        @Override
        public boolean exists() {
            return true;
        }

        @Override
        public long contentLength() {
            return rangeLength;
        }

        @Override
        public InputStream getInputStream() throws IOException {
            return new ChunkedDatabaseInputStream(key, rangeStart, rangeLength);
        }
    }

    private final class ChunkedDatabaseInputStream extends InputStream {
        private final String key;
        private final long endExclusive;
        private long position;
        private int loadedChunkIndex = -1;
        private byte[] currentChunk = new byte[0];

        ChunkedDatabaseInputStream(String key, long rangeStart, long rangeLength) {
            this.key = key;
            this.position = rangeStart;
            this.endExclusive = rangeStart + rangeLength;
        }

        @Override
        public int read() throws IOException {
            byte[] single = new byte[1];
            int count = read(single, 0, 1);
            return count == -1 ? -1 : (single[0] & 0xFF);
        }

        @Override
        public int read(byte[] b, int off, int len) throws IOException {
            if (len == 0) return 0;
            if (position >= endExclusive) return -1;

            int chunkIndex = (int) (position / CHUNK_SIZE);
            if (chunkIndex != loadedChunkIndex) {
                List<byte[]> rows = database.query(
                        "SELECT content FROM book_file_chunks WHERE storage_key = ? AND chunk_index = ?",
                        (rs, rowNum) -> rs.getBytes(1),
                        key, chunkIndex);
                if (rows.isEmpty()) {
                    throw new IOException("Missing file chunk " + chunkIndex + " for " + key);
                }
                currentChunk = rows.getFirst();
                long requiredThrough = Math.min(endExclusive,
                        ((long) chunkIndex + 1) * CHUNK_SIZE);
                if (currentChunk.length < requiredThrough - (long) chunkIndex * CHUNK_SIZE) {
                    throw new IOException("Truncated stored file chunk " + chunkIndex);
                }
                loadedChunkIndex = chunkIndex;
            }

            int offsetInChunk = (int) (position % CHUNK_SIZE);
            int remainingInChunk = currentChunk.length - offsetInChunk;
            if (remainingInChunk <= 0) {
                throw new IOException("Truncated stored file chunk " + chunkIndex);
            }
            int remainingInRange = (int) Math.min(Integer.MAX_VALUE, endExclusive - position);
            int toCopy = Math.min(len, Math.min(remainingInChunk, remainingInRange));
            System.arraycopy(currentChunk, offsetInChunk, b, off, toCopy);
            position += toCopy;
            return toCopy;
        }
    }
}
