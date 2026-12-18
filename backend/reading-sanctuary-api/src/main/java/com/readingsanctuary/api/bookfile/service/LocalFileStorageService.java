package com.readingsanctuary.api.bookfile.service;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.UUID;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.beans.factory.annotation.Autowired;
import com.readingsanctuary.api.storage.service.BookObjectStorage;
import org.springframework.core.io.Resource;
import org.springframework.core.io.UrlResource;
import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;

@Service
public class LocalFileStorageService {

    private final Path storageRoot;

    @Autowired(required = false)
    private BookObjectStorage objects;

    @Autowired(required = false)
    private DatabaseFileStorage databaseFiles;

    @Autowired(required = false)
    private org.springframework.jdbc.core.JdbcTemplate database;

    public String storeCoverBytes(byte[] bytes, String extension) throws IOException {
        if (database == null) return storeBytes(bytes, extension);
        String key = "db-cover-" + UUID.randomUUID() + "." + extension;
        database.update("INSERT INTO book_cover_assets (storage_key, content) VALUES (?, ?)", key, bytes);
        return key;
    }

    public LocalFileStorageService(
            @Value("${app.storage.local-root}") String storageRoot) throws IOException {

        this.storageRoot = Path.of(storageRoot).toAbsolutePath().normalize();
        Files.createDirectories(this.storageRoot);
    }

    public String store(MultipartFile file, String extension) throws IOException {

        String storageKey = UUID.randomUUID() + "." + extension;
        Path destination = storageRoot.resolve(storageKey).normalize();

        if (!destination.startsWith(storageRoot)) {
            throw new IOException("Invalid storage path");
        }

        try {
            try (InputStream inputStream = file.getInputStream()) {
                Files.copy(inputStream, destination, StandardCopyOption.REPLACE_EXISTING);
            }
            if (Files.size(destination) != file.getSize()) {
                throw new IOException("Incomplete uploaded file");
            }
            if (objects != null) {
                objects.put("assets/" + storageKey, destination);
                Files.deleteIfExists(destination);
            } else if (databaseFiles != null && databaseFiles.isAvailable()) {
                databaseFiles.put("assets/" + storageKey, destination);
                Files.deleteIfExists(destination);
            }
        } catch (IOException | RuntimeException error) {
            try {
                Files.deleteIfExists(destination);
            } catch (IOException cleanup) {
                error.addSuppressed(cleanup);
            }
            throw error;
        }
        return storageKey;
    }

    public String storeBytes(byte[] bytes, String extension) throws IOException {

        String storageKey = UUID.randomUUID() + "." + extension;
        Path destination = storageRoot.resolve(storageKey).normalize();

        if (!destination.startsWith(storageRoot)) {
            throw new IOException("Invalid storage path");
        }

        if (objects != null) {
            objects.put("assets/" + storageKey, bytes);
        } else if (databaseFiles != null && databaseFiles.isAvailable()) {
            databaseFiles.put("assets/" + storageKey, bytes);
        } else {
            Files.write(destination, bytes);
        }

        return storageKey;
    }

    public Resource load(String storageKey) throws IOException {

        if (storageKey.startsWith("db-cover-") && database != null) {
            var covers = database.query("SELECT content FROM book_cover_assets WHERE storage_key = ?",
                    (row, index) -> row.getBytes(1), storageKey);
            if (covers.isEmpty()) throw new IOException("Cover image not found");
            return new org.springframework.core.io.ByteArrayResource(covers.getFirst());
        }
        Path filePath = storageRoot.resolve(storageKey).normalize();

        if (filePath.startsWith(storageRoot) && Files.exists(filePath) && Files.isReadable(filePath)) {
            return new UrlResource(filePath.toUri());
        }

        if (objects != null && filePath.startsWith(storageRoot)) {
            Resource remote = objects.find(objectKey(storageKey));
            if (remote != null) return remote;
        }

        if (databaseFiles != null && databaseFiles.isAvailable() && filePath.startsWith(storageRoot)) {
            for (String candidate : new String[]{storageKey, "assets/" + storageKey, "books/" + storageKey}) {
                Resource dbResource = databaseFiles.find(candidate);
                if (dbResource != null) return dbResource;
            }
        }

        // Check under books/
        Path inBooks = storageRoot.resolve("books").resolve(storageKey).normalize();
        if (inBooks.startsWith(storageRoot) && Files.exists(inBooks) && Files.isReadable(inBooks)) {
            return new UrlResource(inBooks.toUri());
        }

        // Check under pending/
        Path inPending = storageRoot.resolve("pending").resolve(storageKey).normalize();
        if (inPending.startsWith(storageRoot) && Files.exists(inPending) && Files.isReadable(inPending)) {
            return new UrlResource(inPending.toUri());
        }

        // Check base filename under books/ and pending/
        String baseName = Path.of(storageKey).getFileName().toString();
        Path inBooksBase = storageRoot.resolve("books").resolve(baseName).normalize();
        if (inBooksBase.startsWith(storageRoot) && Files.exists(inBooksBase) && Files.isReadable(inBooksBase)) {
            return new UrlResource(inBooksBase.toUri());
        }

        Path inPendingBase = storageRoot.resolve("pending").resolve(baseName).normalize();
        if (inPendingBase.startsWith(storageRoot) && Files.exists(inPendingBase) && Files.isReadable(inPendingBase)) {
            return new UrlResource(inPendingBase.toUri());
        }

        throw new IOException("File not found or not readable: " + storageKey);
    }

    private static String objectKey(String storageKey) {
        return storageKey.startsWith("books/") || storageKey.startsWith("pending/")
                ? storageKey : "assets/" + storageKey;
    }

    public void delete(String storageKey) throws IOException {
        if (storageKey.startsWith("db-cover-") && database != null) {
            database.update("DELETE FROM book_cover_assets WHERE storage_key = ?", storageKey);
            return;
        }

        Path filePath = storageRoot.resolve(storageKey).normalize();

        if (!filePath.startsWith(storageRoot)) {
            throw new IOException("Invalid storage path");
        }

        if (objects != null) objects.delete(objectKey(storageKey));
        if (databaseFiles != null && databaseFiles.isAvailable()) {
            databaseFiles.delete(storageKey);
            databaseFiles.delete("assets/" + storageKey);
            databaseFiles.delete("books/" + storageKey);
        }
        Files.deleteIfExists(filePath);
    }
}
