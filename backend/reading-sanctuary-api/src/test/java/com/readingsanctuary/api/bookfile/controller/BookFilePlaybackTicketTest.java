package com.readingsanctuary.api.bookfile.controller;

import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.http.HttpStatus;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.server.ResponseStatusException;
import com.readingsanctuary.api.bookfile.service.BookFileService;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class BookFilePlaybackTicketTest {
    private final UUID user = UUID.randomUUID();
    private final UUID book = UUID.randomUUID();
    private final UUID file = UUID.randomUUID();
    private final BookFileService service = mock(BookFileService.class);
    private final BookFileController controller = new BookFileController(service);
    private final Jwt jwt = Jwt.withTokenValue("test")
            .header("alg", "none").subject(user.toString()).build();

    private ByteArrayResource resource(String name) {
        return new ByteArrayResource(new byte[]{0, 1, 2, 3, 4, 5}) {
            @Override public String getFilename() { return name; }
        };
    }

    @BeforeEach void setup() {
        when(service.download(user, book, file)).thenReturn(resource("book.mp3"));
    }

    private String ticket() {
        return (String) controller.issuePlaybackTicket(jwt, book, file).getBody().get("ticket");
    }

    @Test void validTicketSupportsRepeatedRangeRequests() throws Exception {
        String token = ticket();
        var response = controller.stream(book, file, token, "bytes=2-4");
        assertEquals(HttpStatus.PARTIAL_CONTENT, response.getStatusCode());
        assertEquals("bytes 2-4/6", response.getHeaders().getFirst("Content-Range"));
        assertEquals(3, response.getHeaders().getContentLength());
        assertEquals("private, no-store", response.getHeaders().getCacheControl());
        try (var in = response.getBody().getInputStream()) {
            assertArrayEquals(new byte[]{2, 3, 4}, in.readAllBytes());
        }
        assertEquals(HttpStatus.OK, controller.stream(book, file, token, null).getStatusCode());
        verify(service, times(3)).download(user, book, file);
    }

    @Test void invalidAndWrongFileTicketsNeverAccessStorage() {
        String token = ticket();
        clearInvocations(service);
        assertEquals(HttpStatus.UNAUTHORIZED, assertThrows(ResponseStatusException.class,
                () -> controller.stream(book, file, "invalid", null)).getStatusCode());
        assertEquals(HttpStatus.UNAUTHORIZED, assertThrows(ResponseStatusException.class,
                () -> controller.stream(book, UUID.randomUUID(), token, null)).getStatusCode());
        assertEquals(HttpStatus.UNAUTHORIZED, assertThrows(ResponseStatusException.class,
                () -> controller.stream(UUID.randomUUID(), file, token, null)).getStatusCode());
        verifyNoInteractions(service);
    }

    @Test void nonAudioCannotReceiveTicket() {
        when(service.download(user, book, file)).thenReturn(resource("book.pdf"));
        assertEquals(HttpStatus.UNSUPPORTED_MEDIA_TYPE, assertThrows(ResponseStatusException.class,
                () -> controller.issuePlaybackTicket(jwt, book, file)).getStatusCode());
    }

    @Test void ownershipIsRecheckedOnStreaming() {
        String token = ticket();
        when(service.download(user, book, file)).thenThrow(new ResponseStatusException(HttpStatus.NOT_FOUND));
        assertEquals(HttpStatus.NOT_FOUND, assertThrows(ResponseStatusException.class,
                () -> controller.stream(book, file, token, null)).getStatusCode());
    }

    @Test void unsatisfiableRangeIsRejected() throws Exception {
        var response = controller.stream(book, file, ticket(), "bytes=99-100");
        assertEquals(HttpStatus.REQUESTED_RANGE_NOT_SATISFIABLE, response.getStatusCode());
        assertEquals("bytes */6", response.getHeaders().getFirst("Content-Range"));
    }
}
