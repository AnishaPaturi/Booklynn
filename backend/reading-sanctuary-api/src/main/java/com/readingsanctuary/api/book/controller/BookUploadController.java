package com.readingsanctuary.api.book.controller;

import java.io.IOException;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ProblemDetail;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.book.dto.BookResponse;
import com.readingsanctuary.api.book.dto.BookUploadResponse;
import com.readingsanctuary.api.book.dto.CheckDuplicatesRequest;
import com.readingsanctuary.api.book.dto.CheckDuplicatesResponse;
import com.readingsanctuary.api.book.dto.ConfirmBookRequest;
import com.readingsanctuary.api.book.dto.ReconcileUploadResponse;
import com.readingsanctuary.api.book.service.BookUploadService;
import com.readingsanctuary.api.book.service.ChunkedBookUploadService;

import jakarta.validation.Valid;

@RestController
@RequestMapping("/api/v1/books")
public class BookUploadController {

    private final BookUploadService bookUploadService;

    private final ChunkedBookUploadService chunkedUploads;

    public BookUploadController(BookUploadService bookUploadService, ChunkedBookUploadService chunkedUploads) {
        this.bookUploadService = bookUploadService;
        this.chunkedUploads = chunkedUploads;
    }

    @org.springframework.beans.factory.annotation.Value("${booklynn.storage.binary-uploads-enabled:false}")
    private boolean binaryUploadsEnabled;

    private void requireBinaryUploadsEnabled() {
        if (!binaryUploadsEnabled) {
            throw new ResponseStatusException(HttpStatus.GONE,
                    "Cloud file uploads are retired. Import the file on your device.");
        }
    }

    @PostMapping("/upload-chunks")
    public ChunkedBookUploadService.Started startUpload(@RequestBody ChunkUploadRequest request,
            @AuthenticationPrincipal Jwt jwt) throws IOException {
        requireBinaryUploadsEnabled();
        return chunkedUploads.start(UUID.fromString(jwt.getSubject()), request.fileName(), request.size(), request.requestId());
    }

    @GetMapping("/upload-chunks/{id}")
    public ChunkedBookUploadService.UploadStatus uploadStatus(@PathVariable UUID id,
            @AuthenticationPrincipal Jwt jwt) {
        return chunkedUploads.status(UUID.fromString(jwt.getSubject()), id);
    }

    @PostMapping(value = "/upload-chunks/{id}", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<Void> appendUpload(@PathVariable UUID id, @RequestParam long offset,
            @RequestParam("file") MultipartFile file, @AuthenticationPrincipal Jwt jwt) throws IOException {
        requireBinaryUploadsEnabled();
        chunkedUploads.append(UUID.fromString(jwt.getSubject()), id, offset, file);
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/upload-chunks/{id}/finish")
    public ResponseEntity<?> finishUpload(@PathVariable UUID id,
            @RequestParam(name = "async", defaultValue = "false") boolean async,
            @AuthenticationPrincipal Jwt jwt) throws IOException {
        requireBinaryUploadsEnabled();
        UUID userId = UUID.fromString(jwt.getSubject());
        if (async) {
            return ResponseEntity.accepted().body(chunkedUploads.finishAsync(userId, id));
        }
        // Preserve the original synchronous contract for older builds.
        return ResponseEntity.ok(chunkedUploads.finish(userId, id));
    }

    @DeleteMapping("/upload-chunks/{id}")
    public ResponseEntity<Void> cancelUpload(@PathVariable UUID id,
            @AuthenticationPrincipal Jwt jwt) throws IOException {
        chunkedUploads.cancel(UUID.fromString(jwt.getSubject()), id);
        return ResponseEntity.noContent().build();
    }

    public record ChunkUploadRequest(String fileName, long size, UUID requestId) {}

    @ExceptionHandler(ResponseStatusException.class)
    public ResponseEntity<ProblemDetail> handleUploadFailure(ResponseStatusException exception) {
        ProblemDetail problem = ProblemDetail.forStatus(exception.getStatusCode());
        if (exception.getStatusCode().is4xxClientError()) {
            problem.setDetail(exception.getReason());
        }
        return ResponseEntity.status(exception.getStatusCode()).body(problem);
    }

    /**
     * Upload a book file (PDF, EPUB, M4A, MP3, M4B) and either:
     * - Direct upload & save (if title is provided), or
     * - Stage 1 metadata scan (if title is omitted).
     * Derives user identity strictly from the authenticated JWT principal.
     */
    @PostMapping(
            value = "/upload",
            consumes = MediaType.MULTIPART_FORM_DATA_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE
    )
    public ResponseEntity<?> uploadBook(
            @RequestParam("file") MultipartFile file,
            @RequestParam(value = "title", required = false) String title,
            @RequestParam(value = "author", required = false) String author,
            @RequestParam(value = "readingStatus", required = false) String readingStatus,
            @RequestParam(value = "shelfId", required = false) String shelfId,
            @AuthenticationPrincipal Jwt jwt) {

        requireBinaryUploadsEnabled();
        UUID userId = UUID.fromString(jwt.getSubject());

        if (title != null && !title.isBlank()) {
            UUID parsedShelfId = null;
            if (shelfId != null && !shelfId.isBlank()) {
                try {
                    parsedShelfId = UUID.fromString(shelfId);
                } catch (IllegalArgumentException ignored) {}
            }
            BookResponse response = bookUploadService.directUploadAndSave(
                    file, title, author, readingStatus, parsedShelfId, userId);
            return ResponseEntity.status(HttpStatus.CREATED).body(response);
        }

        BookUploadResponse response = bookUploadService.uploadAndExtract(file, userId);
        return ResponseEntity.ok(response);
    }

    /**
     * Repair missing audiobook artwork using a file already in the user's
     * library. Requires the same authenticated ownership as book uploads.
     * Existing custom/extracted covers are preserved.
     */
    @PostMapping("/{bookId}/files/{fileId}/recover-cover")
    public ResponseEntity<BookResponse> recoverAudioCover(
            @PathVariable UUID bookId,
            @PathVariable UUID fileId,
            @AuthenticationPrincipal Jwt jwt) {
        requireBinaryUploadsEnabled();
        UUID userId = UUID.fromString(jwt.getSubject());
        return ResponseEntity.ok()
                .header("Cache-Control", "no-store")
                .body(bookUploadService.recoverAudioCover(userId, bookId, fileId));
    }

    /** Retrieve already-persisted preparation metadata after a lost reply. */
    @GetMapping("/uploads/{id}/metadata")
    public BookUploadResponse preparedMetadata(@PathVariable UUID id,
            @AuthenticationPrincipal Jwt jwt) {
        return bookUploadService.preparedUploadResponse(UUID.fromString(jwt.getSubject()), id.toString());
    }

    /**
     * Stage 2: Confirm edited details, move file to permanent storage, and persist the book.
     */
    @PostMapping(
            value = "/confirm",
            consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE
    )
    public ResponseEntity<BookResponse> confirmBook(
            @Valid @RequestBody ConfirmBookRequest request,
            @AuthenticationPrincipal Jwt jwt) {

        requireBinaryUploadsEnabled();
        UUID userId = UUID.fromString(jwt.getSubject());
        BookResponse response = bookUploadService.confirmBook(request, userId);
        return ResponseEntity.status(HttpStatus.CREATED).body(response);
    }

    /**
     * Batch duplicate pre-check: verify whether discovered files are already in the library.
     */
    @PostMapping(
            value = "/check-duplicates",
            consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE
    )
    public ResponseEntity<CheckDuplicatesResponse> checkDuplicates(
            @Valid @RequestBody CheckDuplicatesRequest request,
            @AuthenticationPrincipal Jwt jwt) {

        UUID userId = UUID.fromString(jwt.getSubject());
        CheckDuplicatesResponse response = bookUploadService.checkDuplicates(request, userId);
        return ResponseEntity.ok(response);
    }

    /**
     * Reconcile client state after dropped connection or timeout.
     */
    @GetMapping(
            value = "/reconcile",
            produces = MediaType.APPLICATION_JSON_VALUE
    )
    public ResponseEntity<ReconcileUploadResponse> reconcileUpload(
            @RequestParam(name = "checksum", required = false) String checksum,
            @RequestParam(name = "uploadId", required = false) String uploadId,
            @AuthenticationPrincipal Jwt jwt) {

        UUID userId = UUID.fromString(jwt.getSubject());
        ReconcileUploadResponse response = bookUploadService.reconcileUpload(userId, checksum, uploadId);
        return ResponseEntity.ok(response);
    }
}
