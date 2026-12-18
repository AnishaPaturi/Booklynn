package com.readingsanctuary.api.book.service;

import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;

import org.springframework.http.HttpStatus;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.book.dto.BookUploadResponse;

@Service
public class ChunkedBookUploadService {
    public static final int CHUNK_BYTES = 4 * 1024 * 1024;
    private static final long MAX_BYTES = 2L * 1024 * 1024 * 1024;
    private static final Duration EXPIRATION = Duration.ofHours(24);
    private static final int MAX_SESSIONS = 64;

    private final BookUploadService uploads;
    private final Map<UUID, Session> sessions = new ConcurrentHashMap<>();

    public ChunkedBookUploadService(BookUploadService uploads) {
        this.uploads = uploads;
    }

    public Started start(UUID user, String name, long size) throws IOException {
        return start(user, name, size, null);
    }

    public synchronized Started start(UUID user, String name, long size, UUID requestId) throws IOException {
        if (size <= 0 || size > MAX_BYTES) {
            throw new ResponseStatusException(HttpStatus.PAYLOAD_TOO_LARGE, "Book files must be at most 2 GiB");
        }
        if (name == null || name.isBlank() || name.length() > 255) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid book filename");
        }
        cleanup();
        Session existing = sessions.get(user);
        if (existing != null) {
            // If the first start response was lost, the same authenticated
            // client's retry must return the same session instead of locking
            // the account out of large uploads for the next 24 hours.
            if (requestId != null && existing.id.equals(requestId)
                    && existing.name.equals(name) && existing.size == size) {
                existing.touched = Instant.now();
                return new Started(existing.id, CHUNK_BYTES);
            }
            throw new ResponseStatusException(HttpStatus.CONFLICT, "A large book upload is already in progress");
        }
        if (sessions.size() >= MAX_SESSIONS) {
            throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "Large upload slots are busy. Please retry.");
        }
        UUID uploadId = requestId != null ? requestId : UUID.randomUUID();
        sessions.put(user, new Session(uploadId, name, size, Files.createTempFile("booklynn-upload-", ".part")));
        return new Started(uploadId, CHUNK_BYTES);
    }

    public void append(UUID user, UUID id, long offset, MultipartFile chunk) throws IOException {
        Session session = session(user, id);
        synchronized (session) {
            requireActive(user, session);
            long count = chunk.getSize();
            if (offset != session.offset || count <= 0 || count > CHUNK_BYTES
                    || count > session.size - session.offset) {
                throw new ResponseStatusException(HttpStatus.CONFLICT, "Invalid book upload chunk");
            }
            try (var input = chunk.getInputStream();
                    var output = Files.newOutputStream(session.path, StandardOpenOption.APPEND)) {
                if (input.transferTo(output) != count) throw new IOException("Incomplete book chunk");
            } catch (IOException error) {
                try (var channel = Files.newByteChannel(session.path, StandardOpenOption.WRITE)) {
                    channel.truncate(offset);
                }
                throw error;
            }
            session.offset += count;
            session.touched = Instant.now();
        }
    }

    public BookUploadResponse finish(UUID user, UUID id) throws IOException {
        Session session = session(user, id);
        synchronized (session) {
            requireActive(user, session);
            if (session.offset != session.size) {
                throw new ResponseStatusException(HttpStatus.CONFLICT, "Book upload is incomplete");
            }
            try {
                return uploads.uploadAndExtract(new AssembledFile(session.path, session.name, session.size), user);
            } finally {
                remove(user, session);
            }
        }
    }

    public void cancel(UUID user, UUID id) throws IOException {
        Session session = session(user, id);
        synchronized (session) {
            requireActive(user, session);
            remove(user, session);
        }
    }

    private Session session(UUID user, UUID id) {
        Session session = sessions.get(user);
        if (session == null || !session.id.equals(id)) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Book upload session has expired");
        }
        return session;
    }

    private void requireActive(UUID user, Session session) {
        session(user, session.id);
    }

    private void remove(UUID user, Session session) throws IOException {
        Files.deleteIfExists(session.path);
        sessions.remove(user, session);
    }

    @Scheduled(fixedDelay = 300000)
    public void cleanup() throws IOException {
        Instant cutoff = Instant.now().minus(EXPIRATION);
        for (var entry : sessions.entrySet()) {
            Session session = entry.getValue();
            if (!session.touched.isBefore(cutoff)) continue;
            synchronized (session) {
                if (sessions.get(entry.getKey()) == session && session.touched.isBefore(cutoff)) {
                    remove(entry.getKey(), session);
                }
            }
        }
    }

    public record Started(UUID uploadId, int chunkBytes) {}

    public record UploadStatus(UUID uploadId, String fileName, long totalSize, long receivedBytes, int chunkBytes) {}

    public UploadStatus status(UUID user, UUID id) {
        Session session = session(user, id);
        synchronized (session) {
            requireActive(user, session);
            return new UploadStatus(session.id, session.name, session.size, session.offset, CHUNK_BYTES);
        }
    }

    private static final class Session {
        final UUID id;
        final String name;
        final long size;
        final Path path;
        volatile Instant touched = Instant.now();
        long offset;

        Session(UUID id, String name, long size, Path path) {
            this.id = id;
            this.name = name;
            this.size = size;
            this.path = path;
        }
    }

    private record AssembledFile(Path path, String filename, long size) implements MultipartFile {
        @Override public String getName() { return "file"; }
        @Override public String getOriginalFilename() { return filename; }
        @Override public String getContentType() { return "application/octet-stream"; }
        @Override public boolean isEmpty() { return size == 0; }
        @Override public long getSize() { return size; }
        @Override public byte[] getBytes() throws IOException { return Files.readAllBytes(path); }
        @Override public InputStream getInputStream() throws IOException { return Files.newInputStream(path); }
        @Override public void transferTo(File destination) throws IOException {
            Files.copy(path, destination.toPath(), java.nio.file.StandardCopyOption.REPLACE_EXISTING);
        }
    }
}
