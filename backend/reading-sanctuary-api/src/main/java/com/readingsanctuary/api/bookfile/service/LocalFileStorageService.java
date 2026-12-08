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

    @Autowired
    private com.readingsanctuary.api.storage.service.DatabaseBookStorage durable;

    @Autowired(required = false)
    private BookObjectStorage objects;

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

        try (InputStream inputStream = file.getInputStream()) {
            durable.put(storageKey, inputStream);
        }
        return storageKey;
    }

    public String storeBytes(byte[] bytes, String extension) throws IOException {

        String storageKey = UUID.randomUUID() + "." + extension;
        Path destination = storageRoot.resolve(storageKey).normalize();

        if (!destination.startsWith(storageRoot)) {
            throw new IOException("Invalid storage path");
        }

        try (InputStream in = new java.io.ByteArrayInputStream(bytes)) {
            durable.put(storageKey, in);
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
        Resource stored = durable.find(storageKey);
        if (stored != null) return stored;
        Path filePath = storageRoot.resolve(storageKey).normalize();

        if (filePath.startsWith(storageRoot) && Files.exists(filePath) && Files.isReadable(filePath)) {
            return durable.migrateLegacy(storageKey, new UrlResource(filePath.toUri()));
        }

        if (objects != null && filePath.startsWith(storageRoot)) {
            Resource remote = objects.find("assets/" + storageKey);
            if (remote != null) return durable.migrateLegacy(storageKey, remote);
        }

        // Check under books/
        Path inBooks = storageRoot.resolve("books").resolve(storageKey).normalize();
        if (inBooks.startsWith(storageRoot) && Files.exists(inBooks) && Files.isReadable(inBooks)) {
            return durable.migrateLegacy(storageKey, new UrlResource(inBooks.toUri()));
        }

        // Check under pending/
        Path inPending = storageRoot.resolve("pending").resolve(storageKey).normalize();
        if (inPending.startsWith(storageRoot) && Files.exists(inPending) && Files.isReadable(inPending)) {
            return durable.migrateLegacy(storageKey, new UrlResource(inPending.toUri()));
        }

        // Check base filename under books/ and pending/
        String baseName = Path.of(storageKey).getFileName().toString();
        Path inBooksBase = storageRoot.resolve("books").resolve(baseName).normalize();
        if (inBooksBase.startsWith(storageRoot) && Files.exists(inBooksBase) && Files.isReadable(inBooksBase)) {
            return durable.migrateLegacy(storageKey, new UrlResource(inBooksBase.toUri()));
        }

        Path inPendingBase = storageRoot.resolve("pending").resolve(baseName).normalize();
        if (inPendingBase.startsWith(storageRoot) && Files.exists(inPendingBase) && Files.isReadable(inPendingBase)) {
            return durable.migrateLegacy(storageKey, new UrlResource(inPendingBase.toUri()));
        }

        throw new IOException("File not found or not readable: " + storageKey);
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

        durable.delete(storageKey);
        if (objects != null) objects.delete("assets/" + storageKey);
        Files.deleteIfExists(filePath);
    }
}
