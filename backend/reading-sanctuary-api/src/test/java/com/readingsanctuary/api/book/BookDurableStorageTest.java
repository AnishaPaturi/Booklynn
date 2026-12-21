package com.readingsanctuary.api.book;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

import java.nio.file.Files;
import java.nio.file.Path;
import java.io.IOException;
import java.util.Arrays;
import java.util.Random;
import java.util.UUID;
import com.readingsanctuary.api.bookfile.service.LocalFileStorageService;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.util.ReflectionTestUtils;

import com.readingsanctuary.api.book.service.BookStorageService;
import com.readingsanctuary.api.bookfile.service.DatabaseFileStorage;
import com.readingsanctuary.api.storage.service.BookObjectStorage;

class BookDurableStorageTest {
    @TempDir
    Path temp;

    @Test
    void defaultStorageRejectsBinaryWritesBeforeDatabaseAccess() throws Exception {
        var database = mock(JdbcTemplate.class);
        var storage = new DatabaseFileStorage(database);
        var file = java.nio.file.Files.writeString(temp.resolve("local.pdf"), "local");
        org.junit.jupiter.api.Assertions.assertThrows(java.io.IOException.class,
                () -> storage.put("pending/local.pdf", file));
        org.mockito.Mockito.verifyNoInteractions(database);
    }

    @Test
    void confirmsAndReadsAnUploadAfterTheLocalFilesystemIsReplaced() throws Exception {
        var objectStorage = mock(BookObjectStorage.class);
        var first = new BookStorageService(temp.resolve("before").toString());
        ReflectionTestUtils.setField(first, "objects", objectStorage);
        byte[] content = {1, 2, 3};
        String pending = first.storePending(new MockMultipartFile("file", content), "pdf");
        verify(objectStorage).put(pending, first.getPath(pending));

        var replacement = new BookStorageService(temp.resolve("after").toString());
        ReflectionTestUtils.setField(replacement, "objects", objectStorage);
        assertFalse(Files.exists(replacement.getPath(pending)));
        var remote = new ByteArrayResource(content);
        when(objectStorage.find(pending)).thenReturn(remote);
        String key = replacement.promoteToPermanent(pending);
        verify(objectStorage).move(pending, key);

        when(objectStorage.find(key)).thenReturn(remote);
        try (var input = replacement.load(key).getInputStream()) {
            assertArrayEquals(content, input.readAllBytes());
        }
        replacement.deleteAccountFile(key);
        verify(objectStorage).delete(key);
    }

    @Test
    void confirmsReadsRangesAndDeletesFileStoredInDatabase() throws Exception {
        var ds = new DriverManagerDataSource("jdbc:h2:mem:bookfiles;DB_CLOSE_DELAY=-1", "sa", "");
        var jdbc = new JdbcTemplate(ds);
        jdbc.execute("CREATE TABLE IF NOT EXISTS book_file_assets (storage_key varchar(1000) PRIMARY KEY, byte_size bigint NOT NULL)");
        jdbc.execute("CREATE TABLE IF NOT EXISTS book_file_chunks (storage_key varchar(1000) NOT NULL REFERENCES book_file_assets(storage_key) ON DELETE CASCADE, chunk_index integer NOT NULL, content bytea NOT NULL, PRIMARY KEY (storage_key, chunk_index))");

        var dbStorage = new DatabaseFileStorage(jdbc);
        ReflectionTestUtils.setField(dbStorage, "binaryUploadsEnabled", true);
        var first = new BookStorageService(temp.resolve("db-before").toString());
        ReflectionTestUtils.setField(first, "databaseFiles", dbStorage);
        byte[] content = "hello neon postgresql chunked storage".getBytes();
        String pending = first.storePending(new MockMultipartFile("file", content), "epub");
        assertTrue(dbStorage.exists(pending));

        var replacement = new BookStorageService(temp.resolve("db-after").toString());
        ReflectionTestUtils.setField(replacement, "databaseFiles", dbStorage);
        String key = replacement.promoteToPermanent(pending);
        assertFalse(dbStorage.exists(pending));
        assertTrue(dbStorage.exists(key));

        try (var input = replacement.load(key).getInputStream()) {
            assertArrayEquals(content, input.readAllBytes());
        }
        try (var slice = ((DatabaseFileStorage.SliceableResource) replacement.load(key)).slice(6, 4).getInputStream()) {
            assertArrayEquals("neon".getBytes(), slice.readAllBytes());
        }
        replacement.deleteAccountFile(key);
        assertFalse(dbStorage.exists(key));
    }
    @Test
    void databaseBatchesStoreEveryChunkAndPreserveCrossChunkRangesOnPromotion() throws Exception {
        var ds = new DriverManagerDataSource("jdbc:h2:mem:" + UUID.randomUUID() + ";DB_CLOSE_DELAY=-1", "sa", "");
        var jdbc = new JdbcTemplate(ds);
        jdbc.execute("CREATE TABLE book_file_assets (storage_key varchar(1000) PRIMARY KEY, byte_size bigint NOT NULL)");
        jdbc.execute("CREATE TABLE book_file_chunks (storage_key varchar(1000) NOT NULL REFERENCES book_file_assets(storage_key) ON DELETE CASCADE, chunk_index integer NOT NULL, content bytea NOT NULL, PRIMARY KEY (storage_key, chunk_index))");
        var storage = new DatabaseFileStorage(jdbc);
        ReflectionTestUtils.setField(storage, "binaryUploadsEnabled", true);
        int chunkSize = 1024 * 1024;
        byte[] content = new byte[9 * chunkSize + 17];
        new Random(42).nextBytes(content);
        Path source = Files.write(temp.resolve("multi.epub"), content);
        storage.put("pending/multi.epub", source);
        assertEquals(10, jdbc.queryForObject(
                "SELECT count(*) FROM book_file_chunks WHERE storage_key = 'pending/multi.epub'", Integer.class));
        storage.move("pending/multi.epub", "books/multi.epub");
        assertFalse(storage.exists("pending/multi.epub"));
        assertEquals(10, jdbc.queryForObject(
                "SELECT count(*) FROM book_file_chunks WHERE storage_key = 'books/multi.epub'", Integer.class));
        try (var input = storage.find("books/multi.epub").getInputStream()) {
            assertArrayEquals(content, input.readAllBytes());
        }
        try (var slice = storage.findRange("books/multi.epub", chunkSize - 5, 15).getInputStream()) {
            assertArrayEquals(Arrays.copyOfRange(content, chunkSize - 5, chunkSize + 10), slice.readAllBytes());
        }
        jdbc.update("UPDATE book_file_chunks SET content = ? WHERE storage_key = ? AND chunk_index = 0",
                new byte[]{1, 2}, "books/multi.epub");
        try (var input = storage.find("books/multi.epub").getInputStream()) {
            assertThrows(IOException.class, input::readAllBytes);
        }
        storage.delete("books/multi.epub");
    }

    @Test
    void directAttachmentOver45MegabytesUsesDurableDatabaseStorage() throws Exception {
        var database = mock(DatabaseFileStorage.class);
        when(database.isAvailable()).thenReturn(true);
        var service = new LocalFileStorageService(temp.resolve("direct").toString());
        ReflectionTestUtils.setField(service, "databaseFiles", database);
        // Previously this size silently stayed on the ephemeral deployment disk.
        var content = new byte[46 * 1024 * 1024];
        var file = new MockMultipartFile("file", "large.m4b", "audio/mp4", content);
        String key = service.store(file, "m4b");
        verify(database).put(eq("assets/" + key), eq(temp.resolve("direct").resolve(key)));
        assertFalse(Files.exists(temp.resolve("direct").resolve(key)));
    }
    @Test
    void failedDatabaseWriteDoesNotAccumulateTemporaryBooks() throws Exception {
        var database = mock(DatabaseFileStorage.class);
        when(database.isAvailable()).thenReturn(true);
        doThrow(new org.springframework.dao.DataAccessResourceFailureException("database disconnected"))
                .when(database).put(anyString(), any(Path.class));
        Path root = temp.resolve("failed");
        var books = new BookStorageService(root.toString());
        ReflectionTestUtils.setField(books, "databaseFiles", database);
        assertThrows(org.springframework.dao.DataAccessResourceFailureException.class,
                () -> books.storePending(new MockMultipartFile("file", new byte[]{1, 2}), "epub"));
        try (var files = Files.list(root.resolve("pending"))) {
            assertEquals(0, files.count());
        }
    }
}
