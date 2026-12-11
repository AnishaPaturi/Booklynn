package com.readingsanctuary.api.book;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

import java.nio.file.Files;
import java.nio.file.Path;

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
}
