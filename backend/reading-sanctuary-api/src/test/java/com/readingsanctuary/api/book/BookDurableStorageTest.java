package com.readingsanctuary.api.book;

import static org.junit.jupiter.api.Assertions.*;
import java.nio.file.Path;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.util.ReflectionTestUtils;
import com.readingsanctuary.api.book.service.BookStorageService;
import com.readingsanctuary.api.storage.service.DatabaseBookStorage;

@SpringBootTest
class BookDurableStorageTest {
    @TempDir Path temp;
    @Autowired DatabaseBookStorage durable;

    @Test
    void confirmsAndReadsAnUploadAfterTheLocalFilesystemIsReplaced() throws Exception {
        var first = new BookStorageService(temp.resolve("before").toString());
        ReflectionTestUtils.setField(first, "durable", durable);
        byte[] content = new byte[2 * 1024 * 1024 + 17];
        new java.util.Random(42).nextBytes(content);
        String pending = first.storePending(new MockMultipartFile("file", content), "pdf");
        String key = null;
        try {
            var replacement = new BookStorageService(temp.resolve("after").toString());
            ReflectionTestUtils.setField(replacement, "durable", durable);
            key = replacement.promoteToPermanent(pending);
            assertNull(durable.find(pending));
            assertEquals(content.length, replacement.load(key).contentLength());
            try (var input = replacement.load(key).getInputStream()) {
                assertArrayEquals(content, input.readAllBytes());
            }
            replacement.deleteAccountFile(key);
            assertNull(durable.find(key));
        } finally {
            durable.delete(pending);
            if (key != null) durable.delete(key);
        }
    }
}
