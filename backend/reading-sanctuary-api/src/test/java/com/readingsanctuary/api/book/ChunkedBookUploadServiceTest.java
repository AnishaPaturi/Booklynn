package com.readingsanctuary.api.book;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import com.readingsanctuary.api.book.dto.BookUploadResponse;

import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.book.service.BookUploadService;
import com.readingsanctuary.api.book.service.ChunkedBookUploadService;
import org.springframework.web.multipart.MultipartFile;

class ChunkedBookUploadServiceTest {
    @Test
    void acceptsTheTwoAudiobookSizesRejectedByThePreviousLimit() throws Exception {
        var service = new ChunkedBookUploadService(mock(BookUploadService.class));
        var user = UUID.randomUUID();
        for (long size : new long[]{761113568, 913537965, 1073741825L}) {
            var id = service.start(user, "audiobook.m4b", size).uploadId();
            service.cancel(user, id);
        }
        assertThrows(ResponseStatusException.class,
                () -> service.start(user, "too-large.m4b", 2147483649L));
    }

    @Test
    void aLostStartReplyCanBeRetriedWithoutCreatingAnotherSession() throws Exception {
        var service = new ChunkedBookUploadService(mock(BookUploadService.class));
        var user = UUID.randomUUID();
        var requestId = UUID.randomUUID();
        var started = service.start(user, "book.m4b", 5, requestId);
        try {
            assertEquals(requestId, started.uploadId());
            assertEquals(started, service.start(user, "book.m4b", 5, requestId));
            assertThrows(ResponseStatusException.class, () -> service.start(
                    user, "different.m4b", 5, requestId));
            assertThrows(ResponseStatusException.class, () -> service.start(
                    user, "book.m4b", 5, UUID.randomUUID()));
            assertEquals(0, service.status(user, requestId).receivedBytes());
        } finally {
            service.cancel(user, requestId);
        }
    }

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
    @Test
    void backgroundPreparationReturnsImmediatelyAndCanBePolledAfterLostResponse() throws Exception {
        var uploads = mock(BookUploadService.class);
        var service = new ChunkedBookUploadService(uploads);
        var user = UUID.randomUUID();
        var id = service.start(user, "book.m4b", 5).uploadId();
        var preparedId = UUID.randomUUID().toString();
        var prepared = new BookUploadResponse(preparedId, "book.m4b", "M4B", "Book", null,
                null, null, null, null, 20, "en", null, "checksum");
        var entered = new CountDownLatch(1);
        var release = new CountDownLatch(1);
        when(uploads.uploadAndExtract(any(), eq(user))).thenAnswer(call -> {
            assertArrayEquals(new byte[]{1, 2, 3, 4, 5}, ((MultipartFile) call.getArgument(0)).getBytes());
            entered.countDown();
            assertTrue(release.await(5, TimeUnit.SECONDS));
            return prepared;
        });
        when(uploads.preparedUploadResponse(user, preparedId)).thenReturn(prepared);
        try {
            service.append(user, id, 0, new MockMultipartFile("file", new byte[]{1, 2, 3, 4, 5}));
            assertEquals("PROCESSING", service.finishAsync(user, id).state());
            assertTrue(entered.await(5, TimeUnit.SECONDS));
            assertEquals("PROCESSING", service.status(user, id).state());
            assertEquals("PROCESSING", service.finishAsync(user, id).state());
            assertThrows(ResponseStatusException.class, () -> service.cancel(user, id));
            assertThrows(ResponseStatusException.class, () -> service.status(UUID.randomUUID(), id));
            release.countDown();
            long deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5);
            var status = service.status(user, id);
            while ("PROCESSING".equals(status.state()) && System.nanoTime() < deadline) {
                Thread.sleep(10);
                status = service.status(user, id);
            }
            assertEquals("READY", status.state());
            assertEquals(prepared, status.result());
            assertEquals(prepared, service.finishAsync(user, id).result());
            verify(uploads, times(1)).uploadAndExtract(any(), eq(user));
            var nextId = service.start(user, "next.epub", 2).uploadId();
            assertNotEquals(id, nextId);
            service.cancel(user, nextId);
        } finally {
            release.countDown();
            service.shutdown();
        }
    }

    @Test
    void backgroundPreparationReportsFailureWithoutExposingInternalErrors() throws Exception {
        var uploads = mock(BookUploadService.class);
        var service = new ChunkedBookUploadService(uploads);
        var user = UUID.randomUUID();
        var id = service.start(user, "book.m4b", 1).uploadId();
        when(uploads.uploadAndExtract(any(), eq(user)))
                .thenThrow(new IllegalStateException("private database details"));
        try {
            service.append(user, id, 0, new MockMultipartFile("file", new byte[]{1}));
            service.finishAsync(user, id);
            long deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5);
            var status = service.status(user, id);
            while ("PROCESSING".equals(status.state()) && System.nanoTime() < deadline) {
                Thread.sleep(10);
                status = service.status(user, id);
            }
            assertEquals("FAILED", status.state());
            assertEquals(500, status.errorStatus());
            assertFalse(status.errorMessage().contains("private database details"));
            assertEquals("FAILED", service.finishAsync(user, id).state());
            verify(uploads, times(1)).uploadAndExtract(any(), eq(user));
            service.cancel(user, id);
        } finally {
            service.shutdown();
        }
    }
}
