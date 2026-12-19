package com.readingsanctuary.api.book;

import java.util.Base64;
import java.util.Optional;
import java.util.UUID;

import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.extractor.ExtractedBookMetadata;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.book.repository.PendingBookUploadRepository;
import com.readingsanctuary.api.book.service.BookMetadataExtractionService;
import com.readingsanctuary.api.book.service.BookStorageService;
import com.readingsanctuary.api.book.service.BookUploadService;
import com.readingsanctuary.api.bookfile.entity.BookFile;
import com.readingsanctuary.api.bookfile.repository.BookFileRepository;
import com.readingsanctuary.api.bookfile.service.LocalFileStorageService;
import com.readingsanctuary.api.bookmetadata.author.repository.AuthorRepository;
import com.readingsanctuary.api.bookmetadata.genre.repository.GenreRepository;
import com.readingsanctuary.api.user.repository.UserRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.http.HttpStatus;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.web.server.ResponseStatusException;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class AudiobookCoverRecoveryTest {
    @Mock UserRepository users;
    @Mock BookRepository books;
    @Mock BookFileRepository files;
    @Mock PendingBookUploadRepository pending;
    @Mock AuthorRepository authors;
    @Mock GenreRepository genres;
    @Mock BookStorageService storage;
    @Mock BookMetadataExtractionService extractor;
    @Mock LocalFileStorageService covers;

    private BookUploadService service;
    private UUID account, bookId, fileId;
    private Book book;

    @BeforeEach
    void setup() {
        service = new BookUploadService(users, books, files, pending, authors,
                genres, storage, extractor, covers, null);
        account = UUID.randomUUID();
        bookId = UUID.randomUUID();
        fileId = UUID.randomUUID();
        book = new Book();
        ReflectionTestUtils.setField(book, "id", bookId);
        book.setTitle("Test audiobook");
    }

    @Test
    void existingCoverIsNeverReplacedAndStorageIsNotOpened() {
        book.setCoverStorageKey("user-custom-cover");
        when(books.findByIdAndCreatedBy_Id(bookId, account)).thenReturn(Optional.of(book));

        assertThat(service.recoverAudioCover(account, bookId, fileId).hasCover()).isTrue();
        verifyNoInteractions(files, storage, extractor, covers);
    }

    @Test
    void anotherUsersBookCannotBeRecovered() {
        when(books.findByIdAndCreatedBy_Id(bookId, account)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.recoverAudioCover(account, bookId, fileId))
                .isInstanceOf(ResponseStatusException.class)
                .satisfies(error -> assertThat(((ResponseStatusException) error).getStatusCode())
                        .isEqualTo(HttpStatus.NOT_FOUND));
        verifyNoInteractions(files, storage, extractor, covers);
    }

    @Test
    void nonAudioAttachmentsAreRejectedWithoutLoadingBytes() {
        BookFile pdf = new BookFile();
        pdf.setFileFormat("PDF");
        when(books.findByIdAndCreatedBy_Id(bookId, account)).thenReturn(Optional.of(book));
        when(files.findByIdAndBook_Id(fileId, bookId)).thenReturn(Optional.of(pdf));

        assertThatThrownBy(() -> service.recoverAudioCover(account, bookId, fileId))
                .isInstanceOf(ResponseStatusException.class)
                .satisfies(error -> assertThat(((ResponseStatusException) error).getStatusCode())
                        .isEqualTo(HttpStatus.UNSUPPORTED_MEDIA_TYPE));
        verifyNoInteractions(storage, extractor, covers);
    }

    @Test
    void recoversEmbeddedJpegWithoutReuploadingAudio() throws Exception {
        BookFile audio = new BookFile();
        audio.setFileName("test.mp3");
        audio.setFileFormat("MP3");
        audio.setStorageKey("books/existing.mp3");
        byte[] jpeg = {(byte) 0xff, (byte) 0xd8, (byte) 0xff, 0x20, 0x13, 0x08};
        String dataUri = "data:image/jpeg;base64," + Base64.getEncoder().encodeToString(jpeg);
        when(books.findByIdAndCreatedBy_Id(bookId, account)).thenReturn(Optional.of(book));
        when(files.findByIdAndBook_Id(fileId, bookId)).thenReturn(Optional.of(audio));
        when(storage.load("books/existing.mp3")).thenReturn(new ByteArrayResource(new byte[]{1, 2, 3}));
        when(extractor.extractMetadata(any(), eq("test.mp3"), eq("mp3")))
                .thenReturn(new ExtractedBookMetadata("Test audiobook", null, "Audiobook",
                        null, null, null, 50, "en", dataUri));
        when(covers.storeCoverBytes(any(), eq("jpg"))).thenReturn("db-cover-recovered.jpg");
        when(books.save(book)).thenReturn(book);

        var result = service.recoverAudioCover(account, bookId, fileId);
        assertThat(result.hasCover()).isTrue();
        assertThat(result.coverUrl()).contains("/api/v1/books/");
        assertThat(book.getCoverStorageKey()).isEqualTo("db-cover-recovered.jpg");
        verify(books).save(book);
    }

    @Test
    void missingEmbeddedArtworkDoesNotChangeTheBook() throws Exception {
        BookFile audio = new BookFile();
        audio.setFileName("test.m4b");
        audio.setFileFormat("M4B");
        audio.setStorageKey("books/missing-art.m4b");
        when(books.findByIdAndCreatedBy_Id(bookId, account)).thenReturn(Optional.of(book));
        when(files.findByIdAndBook_Id(fileId, bookId)).thenReturn(Optional.of(audio));
        when(storage.load("books/missing-art.m4b")).thenReturn(new ByteArrayResource(new byte[]{1, 2}));
        when(extractor.extractMetadata(any(), eq("test.m4b"), eq("m4b")))
                .thenReturn(new ExtractedBookMetadata("Test audiobook", null, "Audiobook",
                        null, null, null, null, "en", null));

        assertThatThrownBy(() -> service.recoverAudioCover(account, bookId, fileId))
                .isInstanceOf(ResponseStatusException.class)
                .satisfies(error -> assertThat(((ResponseStatusException) error).getStatusCode())
                        .isEqualTo(HttpStatus.UNPROCESSABLE_ENTITY));
        verify(books, never()).save(any(Book.class));
    }
}
