package com.readingsanctuary.api.widget;

import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.bookmetadata.cover.service.BookCoverService;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class WidgetCoverControllerTest {

    private final WidgetTokenService tokens =
        mock(WidgetTokenService.class);

    private final BookCoverService covers =
        mock(BookCoverService.class);

    private final WidgetCoverController controller =
        new WidgetCoverController(tokens, covers);

    @Test
    void rejectsInvalidTokenBeforeAccessingCover() {
        UUID bookId = UUID.randomUUID();

        when(tokens.authenticate("invalid"))
            .thenThrow(new ResponseStatusException(
                HttpStatus.UNAUTHORIZED));

        var error = assertThrows(
            ResponseStatusException.class,
            () -> controller.cover("invalid", bookId));

        assertEquals(401, error.getStatusCode().value());
        verifyNoInteractions(covers);
    }

    @Test
    void usesAuthenticatedAccountForCoverAccess() {
        UUID userId = UUID.randomUUID();
        UUID bookId = UUID.randomUUID();

        when(tokens.authenticate("valid"))
            .thenReturn(userId);

        when(covers.getExistingCover(userId, bookId))
            .thenReturn(new BookCoverService.CoverDownload(
                new ByteArrayResource(new byte[]{1, 2, 3}),
                "image/jpeg",
                "cover.jpg"));

        var response = controller.cover("valid", bookId);

        assertEquals(200, response.getStatusCode().value());
        assertEquals("no-store",
            response.getHeaders().getCacheControl());

        verify(covers).getExistingCover(userId, bookId);
    }

    @Test
    void propagatesCoverOwnershipDenial() {
        UUID userId = UUID.randomUUID();
        UUID bookId = UUID.randomUUID();

        when(tokens.authenticate("valid"))
            .thenReturn(userId);

        when(covers.getExistingCover(userId, bookId))
            .thenThrow(new ResponseStatusException(
                HttpStatus.NOT_FOUND));

        var error = assertThrows(
            ResponseStatusException.class,
            () -> controller.cover("valid", bookId));

        assertEquals(404, error.getStatusCode().value());
    }

    @Test
    void rejectsUnsupportedImageType() {
        UUID userId = UUID.randomUUID();
        UUID bookId = UUID.randomUUID();

        when(tokens.authenticate("valid"))
            .thenReturn(userId);

        when(covers.getExistingCover(userId, bookId))
            .thenReturn(new BookCoverService.CoverDownload(
                new ByteArrayResource(new byte[]{1}),
                "text/html",
                "invalid.html"));

        var error = assertThrows(
            ResponseStatusException.class,
            () -> controller.cover("valid", bookId));

        assertEquals(404, error.getStatusCode().value());
    }
}