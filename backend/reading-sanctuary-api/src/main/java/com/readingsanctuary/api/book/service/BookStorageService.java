package com.readingsanctuary.api.book.service;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.time.Instant;
import java.util.Locale;
import java.util.UUID;
import java.util.stream.Stream;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.beans.factory.annotation.Autowired;
import com.readingsanctuary.api.storage.service.BookObjectStorage;
import org.springframework.core.io.Resource;
import org.springframework.core.io.UrlResource;
import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;

@Service
public class BookStorageService {

    private final Path rootDir;
    private final Path pendingDir;
    private final Path booksDir;

    @Autowired
    private com.readingsanctuary.api.storage.service.DatabaseBookStorage durable;

    @Autowired(required = false)
    private BookObjectStorage objects;

    public BookStorageService(
            @Value("${app.storage.local-root:./reading-sanctuary-storage}") String storageRoot) throws IOException {

        this.rootDir = Path.of(storageRoot).toAbsolutePath().normalize();
        this.pendingDir = rootDir.resolve("pending").normalize();
        this.booksDir = rootDir.resolve("books").normalize();

        Files.createDirectories(this.pendingDir);
        Files.createDirectories(this.booksDir);
    }

    /**
     * Stores an uploaded file temporarily into the pending storage area.
     * Generates a UUID-based key to prevent collisions and path traversal.
     */
    public String storePending(MultipartFile file, String extension) throws IOException {
        String cleanExt = extension.toLowerCase(Locale.ROOT).replaceAll("[^a-z0-9]", "");
        String key = "pending/" + UUID.randomUUID() + "." + cleanExt;
        Path destination = rootDir.resolve(key).normalize();

        if (!destination.startsWith(pendingDir)) {
            throw new IOException("Invalid storage path destination");
        }

        try (InputStream in = file.getInputStream()) {
            Files.copy(in, destination, StandardCopyOption.REPLACE_EXISTING);
        }

        try (InputStream in = Files.newInputStream(destination)) {
            durable.put(key, in);
        } catch (IOException | RuntimeException ex) {
            Files.deleteIfExists(destination);
            throw ex;
        }
        return key;
    }

    /**
     * Resolves the actual File/Path for a storage key.
     */
    public Path getPath(String storageKey) throws IOException {
        Path resolved = rootDir.resolve(storageKey).normalize();
        if (!resolved.startsWith(rootDir)) {
            throw new IOException("Path traversal attempt detected");
        }
        if (!Files.exists(resolved)) {
            Resource stored = durable.find(storageKey);
            if (stored != null) {
                Files.createDirectories(resolved.getParent());
                try (InputStream in = stored.getInputStream()) {
                    Files.copy(in, resolved, StandardCopyOption.REPLACE_EXISTING);
                }
            }
        }
        return resolved;
    }

    /**
     * Promotes a file from pending to permanent storage under books/.
     * Returns the permanent storage key.
     */
    public String promoteToPermanent(String pendingKey) throws IOException {
        Path source = rootDir.resolve(pendingKey).normalize();
        if (!source.startsWith(pendingDir)) {
            throw new IOException("Pending file not found: " + pendingKey);
        }

        String fileName = source.getFileName().toString();
        String permanentKey = "books/" + fileName;
        Path target = rootDir.resolve(permanentKey).normalize();

        if (!target.startsWith(booksDir)) {
            throw new IOException("Invalid target storage path");
        }

        if (durable.find(pendingKey) != null) {
            durable.move(pendingKey, permanentKey);
        } else {
            try (InputStream in = load(pendingKey).getInputStream()) {
                durable.put(permanentKey, in);
            }
        }
        Files.deleteIfExists(source);
        return permanentKey;
    }

    /**
     * Loads a file resource by its storage key.
     */
    public Resource load(String storageKey) throws IOException {
        Path filePath = rootDir.resolve(storageKey).normalize();

        if (!filePath.startsWith(rootDir)) {
            throw new IOException("Invalid storage path");
        }

        Resource stored = durable.find(storageKey);
        if (stored != null) return stored;
        if (objects != null) {
            Resource remote = objects.find(storageKey);
            if (remote != null) return durable.migrateLegacy(storageKey, remote);
        }
        Resource resource = new UrlResource(filePath.toUri());
        if (!resource.exists() || !resource.isReadable()) {
            throw new IOException("File not found or not readable: " + storageKey);
        }

        return durable.migrateLegacy(storageKey, resource);
    }

    /**
     * Deletes a file by its storage key.
     */
    public void delete(String storageKey) {
        if (storageKey == null || storageKey.isBlank()) {
            return;
        }
        try {
            deleteAccountFile(storageKey);
        } catch (IOException ignored) {
            // Log in production
        }
    }

    public void deleteAccountFile(String storageKey) throws IOException {
        Path path = rootDir.resolve(storageKey).normalize();
        if (!path.startsWith(rootDir) || path.equals(rootDir)) {
            throw new IOException("Invalid book storage key");
        }
        durable.delete(storageKey);
        if (objects != null) objects.delete(storageKey);
        Files.deleteIfExists(path);
    }

    /**
     * Cleans up pending files older than maxAgeMillis.
     */
    public void cleanExpiredPendingFiles(long maxAgeMillis) {
        durable.cleanExpiredPending(maxAgeMillis);
        long cutoffTime = System.currentTimeMillis() - maxAgeMillis;
        try (Stream<Path> stream = Files.list(pendingDir)) {
            stream.filter(Files::isRegularFile).forEach(path -> {
                try {
                    long lastModified = Files.getLastModifiedTime(path).toMillis();
                    if (lastModified < cutoffTime) {
                        Files.deleteIfExists(path);
                    }
                } catch (IOException ignored) {}
            });
        } catch (IOException ignored) {}
    }
}
