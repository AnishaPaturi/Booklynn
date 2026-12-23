package com.readingsanctuary.api.widget;

import java.util.UUID;

import org.springframework.core.io.Resource;
import org.springframework.http.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.bookmetadata.cover.service.BookCoverService;

@RestController
@RequestMapping("/api/v1/widgets/covers")
public class WidgetCoverController {

    private final WidgetTokenService tokens;
    private final BookCoverService covers;

    public WidgetCoverController(
            WidgetTokenService tokens,
            BookCoverService covers) {
        this.tokens = tokens;
        this.covers = covers;
    }

    @GetMapping("/{bookId}")
    public ResponseEntity<Resource> cover(
            @RequestHeader(
                value = "X-Widget-Token",
                required = false
            ) String token,
            @PathVariable UUID bookId) {

        UUID userId = tokens.authenticate(token);

        var cover = covers.getExistingCover(userId, bookId);

        MediaType type;

        try {
            type = MediaType.parseMediaType(
                cover.contentType()
            );
        } catch (Exception e) {
            throw new ResponseStatusException(
                HttpStatus.NOT_FOUND
            );
        }

        if (!MediaType.IMAGE_JPEG.equals(type) &&
            !MediaType.IMAGE_PNG.equals(type) &&
            !"image/webp".equals(type.toString())) {
            throw new ResponseStatusException(
                HttpStatus.NOT_FOUND
            );
        }

        return ResponseEntity.ok()
            .contentType(type)
            .cacheControl(CacheControl.noStore())
            .header("X-Content-Type-Options", "nosniff")
            .body(cover.resource());
    }
}
