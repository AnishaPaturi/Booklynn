package com.readingsanctuary.api.book;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.book.service.BookUploadService;
import com.readingsanctuary.api.book.service.ChunkedBookUploadService;
import org.springframework.web.multipart.MultipartFile;

class ChunkedBookUploadServiceTest {
    @Test
    void assemblesBytesInOrderAndUsesTheNormalUploadPipeline() throws Exception {
        var uploads = mock(BookUploadService.class);
        var service = new ChunkedBookUploadService(uploads);
        var user = UUID.randomUUID();
        var id = service.start(user, "book.m4b", 5).uploadId();

        when(uploads.uploadAndExtract(any(), eq(user))).thenAnswer(call -> {
            MultipartFile complete = call.getArgument(0);
            assertEquals("book.m4b", complete.getOriginalFilename());
            assertArrayEquals(new byte[]{1, 2, 3, 4, 5}, complete.getBytes());
            return null;
        });

        service.append(user, id, 0, new MockMultipartFile("file", new byte[]{1, 2}));
        assertThrows(ResponseStatusException.class, () -> service.finish(user, id));
        assertThrows(ResponseStatusException.class, () -> service.append(UUID.randomUUID(), id, 2,
                new MockMultipartFile("file", new byte[]{3, 4, 5})));
        assertThrows(ResponseStatusException.class, () -> service.append(user, id, 0,
                new MockMultipartFile("file", new byte[]{3, 4, 5})));
        service.append(user, id, 2, new MockMultipartFile("file", new byte[]{3, 4, 5}));
        service.finish(user, id);
        verify(uploads).uploadAndExtract(any(), eq(user));
        assertThrows(ResponseStatusException.class, () -> service.finish(user, id));
    }
}
