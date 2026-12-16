package com.readingsanctuary.api.phased;

import java.io.IOException;
import java.util.UUID;

import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

@RestController
@RequestMapping("/api/v1")
public class EbookReaderController {

    private final EbookReaderService readerService;

    public EbookReaderController(EbookReaderService readerService) {
        this.readerService = readerService;
    }

    @PostMapping(value = "/reader/inspect", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public EbookReaderService.InspectResult inspectEbook(
            @RequestParam("file") MultipartFile file,
            @RequestHeader(value = "X-Document-Password", required = false) String password) throws IOException {
        return readerService.inspectUpload(file, password);
    }

    @GetMapping("/books/{bookId}/files/{fileId}/document")
    public EbookReaderService.DocumentManifest loadDocument(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID fileId,
            @RequestParam(defaultValue = "true") boolean includeContent,
            @RequestHeader(value = "X-Document-Password", required = false) String password) {
        return readerService.loadDocument(UUID.fromString(jwt.getSubject()), bookId, fileId, password, includeContent);
    }

    @GetMapping("/books/{bookId}/files/{fileId}/pdf/page/{pageNumber}/render")
    public ResponseEntity<byte[]> renderPdfPage(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID fileId,
            @PathVariable int pageNumber,
            @RequestParam(defaultValue = "144") int dpi,
            @RequestHeader(value = "X-Document-Password", required = false) String password) {
        byte[] png = readerService.renderPdfPagePng(UUID.fromString(jwt.getSubject()), bookId, fileId, pageNumber, dpi, password);
        return ResponseEntity.ok()
                .cacheControl(CacheControl.noStore())
                .contentType(MediaType.IMAGE_PNG)
                .body(png);
    }

    @GetMapping("/books/{bookId}/files/{fileId}/pdf/page/{pageNumber}/text")
    public EbookReaderService.PdfPageText readPdfPageText(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID fileId,
            @PathVariable int pageNumber,
            @RequestHeader(value = "X-Document-Password", required = false) String password) {
        return readerService.readPdfPageText(UUID.fromString(jwt.getSubject()), bookId, fileId, pageNumber, password);
    }

    @GetMapping("/books/{bookId}/files/{fileId}/search")
    public EbookReaderService.SearchResponse searchBook(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID fileId,
            @RequestParam("q") String query,
            @RequestParam(required = false) Integer maxChapter,
            @RequestParam(required = false) Integer maxPage,
            @RequestHeader(value = "X-Document-Password", required = false) String password) {
        return readerService.search(UUID.fromString(jwt.getSubject()), bookId, fileId, query, maxChapter, maxPage, password);
    }
}
