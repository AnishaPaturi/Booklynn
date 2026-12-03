package com.readingsanctuary.api.book;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

import java.nio.file.Files;
import java.nio.file.Path;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.util.ReflectionTestUtils;

import com.readingsanctuary.api.book.service.BookStorageService;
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
}
