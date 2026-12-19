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
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;

import jakarta.annotation.PreDestroy;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import org.springframework.http.HttpStatus;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.book.dto.BookUploadResponse;

@Service
public class ChunkedBookUploadService {
    // Matches the existing Flutter client's maximum negotiated chunk size.
    public static final int CHUNK_BYTES = 8 * 1024 * 1024;
    private static final long MAX_BYTES = 2L * 1024 * 1024 * 1024;
    private static final Duration EXPIRATION = Duration.ofHours(24);
    private static final Duration RESULT_EXPIRATION = Duration.ofMinutes(15);
    private static final int MAX_SESSIONS = 64;
    private static final Logger log = LoggerFactory.getLogger(ChunkedBookUploadService.class);

    private final BookUploadService uploads;
    private final Map<UUID, Session> sessions = new ConcurrentHashMap<>();
    // Bound finalization memory, database connections and temporary files.
    // Keep the request thread free while a large attachment is written to Neon.
    private final ThreadPoolExecutor preparation = new ThreadPoolExecutor(
            2, 2, 0, TimeUnit.MILLISECONDS, new ArrayBlockingQueue<>(8), runnable -> {
                var thread = new Thread(runnable, "booklynn-upload-prepare");
                thread.setDaemon(true);
                return thread;
            });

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
            synchronized (existing) {
                if (sessions.get(user) == existing) {
                    // Retry of the same start request after its response was lost.
                    if (requestId != null && existing.id.equals(requestId)
                            && existing.name.equals(name) && existing.size == size) {
                        existing.touched = Instant.now();
                        return new Started(existing.id, CHUNK_BYTES);
                    }
                    if (existing.phase == Phase.READY || existing.phase == Phase.FAILED) {
                        remove(user, existing);
                    } else {
                        throw new ResponseStatusException(HttpStatus.CONFLICT, "A large book upload is already in progress");
                    }
                }
            }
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
            if (session.phase != Phase.UPLOADING || offset != session.offset || count <= 0 || count > CHUNK_BYTES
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
            if (session.phase != Phase.UPLOADING || session.offset != session.size) {
                throw new ResponseStatusException(HttpStatus.CONFLICT, "Book upload is incomplete or already being prepared");
            }
            session.phase = Phase.PROCESSING;
        }
        try {
            return uploads.uploadAndExtract(new AssembledFile(session.path, session.name, session.size), user);
        } finally {
            synchronized (session) {
                remove(user, session);
            }
        }
    }

    /**
     * Queue the completed upload once and return immediately. Clients poll the
     * same account-scoped session, including after a lost finish response.
     */
    public UploadStatus finishAsync(UUID user, UUID id) {
        Session session = session(user, id);
        synchronized (session) {
            requireActive(user, session);
            if (session.offset != session.size) {
                throw new ResponseStatusException(HttpStatus.CONFLICT, "Book upload is incomplete");
            }
            if (session.phase == Phase.UPLOADING) {
                session.phase = Phase.PROCESSING;
                session.touched = Instant.now();
                try {
                    preparation.execute(() -> prepare(user, session));
                } catch (RejectedExecutionException busy) {
                    session.phase = Phase.UPLOADING;
                    throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE,
                            "Book preparation is busy. Please retry.");
                }
            }
            return snapshot(user, session);
        }
    }

    private void prepare(UUID user, Session session) {
        String preparedId = null;
        Integer failureStatus = 500;
        String failureMessage = "The server could not prepare the book. Please retry.";
        try {
            BookUploadResponse response = uploads.uploadAndExtract(
                    new AssembledFile(session.path, session.name, session.size), user);
            if (response == null || response.uploadId() == null) {
                throw new IOException("Missing prepared upload ID");
            }
            preparedId = response.uploadId();
            failureStatus = null;
            failureMessage = null;
        } catch (ResponseStatusException error) {
            failureStatus = error.getStatusCode().value();
            failureMessage = error.getStatusCode().is4xxClientError()
                    ? error.getReason() : "The server could not prepare the book. Please retry.";
            log.warn("Book preparation failed for upload {} (HTTP {})", session.id, failureStatus, error);
        } catch (Exception error) {
            failureStatus = 500;
            failureMessage = "The server could not prepare the book. Please retry.";
            log.error("Book preparation failed for upload {}", session.id, error);
        } finally {
            synchronized (session) {
                session.preparedId = preparedId;
                session.failureStatus = failureStatus;
                session.failureMessage = failureMessage;
                session.phase = preparedId != null ? Phase.READY : Phase.FAILED;
                session.touched = Instant.now();
                try {
                    Files.deleteIfExists(session.path);
                } catch (IOException error) {
                    log.warn("Could not remove temporary upload {}", session.id, error);
                }
            }
        }
    }

    public void cancel(UUID user, UUID id) throws IOException {
        Session session = session(user, id);
        synchronized (session) {
            requireActive(user, session);
            if (session.phase == Phase.PROCESSING) {
                // The worker owns the temporary file until it completes.
                // Do not delete it while it is being persisted.
                throw new ResponseStatusException(HttpStatus.CONFLICT, "Book is being prepared");
            }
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
        Instant now = Instant.now();
        for (var entry : sessions.entrySet()) {
            Session session = entry.getValue();
            Phase phase = session.phase;
            if (phase == Phase.PROCESSING) continue;
            Duration lifetime = phase == Phase.UPLOADING ? EXPIRATION : RESULT_EXPIRATION;
            if (!session.touched.isBefore(now.minus(lifetime))) continue;
            synchronized (session) {
                if (sessions.get(entry.getKey()) != session || session.phase == Phase.PROCESSING) continue;
                lifetime = session.phase == Phase.UPLOADING ? EXPIRATION : RESULT_EXPIRATION;
                if (session.touched.isBefore(now.minus(lifetime))) remove(entry.getKey(), session);
            }
        }
    }

    @PreDestroy
    public void shutdown() {
        preparation.shutdownNow();
    }

    public record Started(UUID uploadId, int chunkBytes) {}

    public record UploadStatus(UUID uploadId, String fileName, long totalSize, long receivedBytes,
            int chunkBytes, String state, BookUploadResponse result, Integer errorStatus, String errorMessage) {}

    public UploadStatus status(UUID user, UUID id) {
        Session session = session(user, id);
        synchronized (session) {
            requireActive(user, session);
            return snapshot(user, session);
        }
    }

    private UploadStatus snapshot(UUID user, Session session) {
        // Keep only the prepared ID in memory, not large cover images.
        BookUploadResponse result = session.phase == Phase.READY
                ? uploads.preparedUploadResponse(user, session.preparedId) : null;
        return new UploadStatus(session.id, session.name, session.size, session.offset, CHUNK_BYTES,
                session.phase.name(), result, session.failureStatus, session.failureMessage);
    }

    private enum Phase { UPLOADING, PROCESSING, READY, FAILED }

    private static final class Session {
        final UUID id;
        final String name;
        final long size;
        final Path path;
        volatile Instant touched = Instant.now();
        long offset;
        volatile Phase phase = Phase.UPLOADING;
        String preparedId;
        Integer failureStatus;
        String failureMessage;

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
