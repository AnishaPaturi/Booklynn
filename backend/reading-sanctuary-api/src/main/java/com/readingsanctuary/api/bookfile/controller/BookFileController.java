package com.readingsanctuary.api.bookfile.controller;

import java.io.IOException;
import java.io.InputStream;
import java.util.List;
import java.util.Locale;
import java.util.UUID;

import org.springframework.core.io.AbstractResource;
import org.springframework.core.io.Resource;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpRange;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import com.readingsanctuary.api.bookfile.dto.BookFileResponse;
import com.readingsanctuary.api.bookfile.service.BookFileService;
import com.readingsanctuary.api.bookfile.service.DatabaseFileStorage;

@RestController
@RequestMapping("/api/v1/books/{bookId}/files")
public class BookFileController {

    private final BookFileService bookFileService;

    public BookFileController(BookFileService bookFileService) {
        this.bookFileService = bookFileService;
    }

    @PostMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<BookFileResponse> upload(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @RequestParam("file") MultipartFile file) {

        UUID userId = UUID.fromString(jwt.getSubject());

        BookFileResponse response =
                bookFileService.upload(userId, bookId, file);

        return ResponseEntity.status(201).body(response);
    }

    @GetMapping
    public ResponseEntity<List<BookFileResponse>> getFiles(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId) {

        UUID userId = UUID.fromString(jwt.getSubject());

        return ResponseEntity.ok(
                bookFileService.getFiles(userId, bookId));
    }

    @GetMapping("/{fileId}")
    public ResponseEntity<Resource> download(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID fileId,
            @RequestHeader(value = HttpHeaders.RANGE, required = false) String rangeHeader) throws IOException {

        UUID userId = UUID.fromString(jwt.getSubject());

        Resource resource =
                bookFileService.download(userId, bookId, fileId);
        String filename = resource.getFilename();
        MediaType mediaType = resolveMediaType(filename);
        long contentLength = resource.contentLength();

        if (rangeHeader != null && !rangeHeader.isBlank() && contentLength > 0) {
            List<HttpRange> ranges;
            try {
                ranges = HttpRange.parseRanges(rangeHeader);
            } catch (IllegalArgumentException ex) {
                return ResponseEntity.status(HttpStatus.REQUESTED_RANGE_NOT_SATISFIABLE)
                        .header(HttpHeaders.CONTENT_RANGE, "bytes */" + contentLength)
                        .build();
            }
            if (!ranges.isEmpty()) {
                HttpRange range = ranges.getFirst();
                long start = range.getRangeStart(contentLength);
                long end = range.getRangeEnd(contentLength);
                if (start < 0 || start >= contentLength || end < start || end >= contentLength) {
                    return ResponseEntity.status(HttpStatus.REQUESTED_RANGE_NOT_SATISFIABLE)
                            .header(HttpHeaders.CONTENT_RANGE, "bytes */" + contentLength)
                            .header(HttpHeaders.ACCEPT_RANGES, "bytes")
                            .build();
                }
                long sliceLength = end - start + 1;
                Resource partial = resource instanceof DatabaseFileStorage.SliceableResource sliceable
                        ? sliceable.slice(start, sliceLength)
                        : boundedSlice(resource, start, sliceLength);
                return ResponseEntity.status(HttpStatus.PARTIAL_CONTENT)
                        .contentType(mediaType)
                        .header(HttpHeaders.ACCEPT_RANGES, "bytes")
                        .header(HttpHeaders.CONTENT_RANGE, "bytes " + start + "-" + end + "/" + contentLength)
                        .contentLength(sliceLength)
                        .body(partial);
            }
        }

        return ResponseEntity.ok()
                .contentType(mediaType)
                .header(HttpHeaders.ACCEPT_RANGES, "bytes")
                .header(
                        HttpHeaders.CONTENT_DISPOSITION,
                        ContentDisposition.attachment()
                                .filename(filename)
                                .build()
                                .toString()
                )
                .contentLength(contentLength)
                .body(resource);
    }

    private static MediaType resolveMediaType(String filename) {
        if (filename == null) return MediaType.APPLICATION_OCTET_STREAM;
        String lower = filename.toLowerCase(Locale.ROOT);
        if (lower.endsWith(".mp3")) return MediaType.valueOf("audio/mpeg");
        if (lower.endsWith(".m4b") || lower.endsWith(".m4a")) return MediaType.valueOf("audio/mp4");
        if (lower.endsWith(".pdf")) return MediaType.APPLICATION_PDF;
        if (lower.endsWith(".epub")) return MediaType.valueOf("application/epub+zip");
        return MediaType.APPLICATION_OCTET_STREAM;
    }

    private static Resource boundedSlice(Resource source, long start, long sliceLength) {
        return new AbstractResource() {
            @Override
            public String getDescription() { return source.getDescription(); }

            @Override
            public String getFilename() { return source.getFilename(); }

            @Override
            public long contentLength() { return sliceLength; }

            @Override
            public InputStream getInputStream() throws IOException {
                InputStream in = source.getInputStream();
                try {
                    in.skipNBytes(start);
                } catch (IOException | RuntimeException error) {
                    try {
                        in.close();
                    } catch (IOException closeError) {
                        error.addSuppressed(closeError);
                    }
                    throw error;
                }
                return new java.io.FilterInputStream(in) {
                    private long remaining = sliceLength;

                    @Override
                    public int read() throws IOException {
                        if (remaining <= 0) return -1;
                        int b = super.read();
                        if (b != -1) remaining--;
                        return b;
                    }

                    @Override
                    public int read(byte[] b, int off, int len) throws IOException {
                        if (remaining <= 0) return -1;
                        int toRead = (int) Math.min(len, remaining);
                        int read = super.read(b, off, toRead);
                        if (read > 0) remaining -= read;
                        return read;
                    }
                };
            }
        };
    }

    @DeleteMapping("/{fileId}")
    public ResponseEntity<Void> delete(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID fileId) {

        UUID userId = UUID.fromString(jwt.getSubject());

        bookFileService.delete(userId, bookId, fileId);

        return ResponseEntity.noContent().build();
    }
}
