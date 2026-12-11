package com.readingsanctuary.api.bookfile.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.nio.file.Path;

import com.readingsanctuary.api.storage.service.BookObjectStorage;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.test.util.ReflectionTestUtils;

class RemoteBookFileStorageTest {
    @TempDir Path directory;

    @Test
    void readsAndDeletesCloudImportByItsFinalizedKey() throws Exception {
        var storage = new LocalFileStorageService(directory.toString());
        var objects = mock(BookObjectStorage.class);
        ReflectionTestUtils.setField(storage, "objects", objects);
        String key = "books/ios-test.epub";
        byte[] content = {1, 2, 3};
        when(objects.find(key)).thenReturn(new ByteArrayResource(content));

        try (var input = storage.load(key).getInputStream()) {
            assertThat(input.readAllBytes()).isEqualTo(content);
        }
        storage.delete(key);
        verify(objects).delete(key);
    }
}
