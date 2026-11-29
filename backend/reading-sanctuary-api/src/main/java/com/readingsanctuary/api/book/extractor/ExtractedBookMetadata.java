package com.readingsanctuary.api.book.extractor;

public record ExtractedBookMetadata(
    String title,
    String author,
    String genre,
    String description,
    String isbn,
    Integer pages,
    Integer durationSeconds,
    String language,
    String coverBase64,
    String series
) {
    public ExtractedBookMetadata(String title, String author, String genre,
            String description, String isbn, Integer pages, Integer durationSeconds,
            String language, String coverBase64) {
        this(title, author, genre, description, isbn, pages, durationSeconds, language, coverBase64, null);
    }

    public static ExtractedBookMetadata empty() {
        return new ExtractedBookMetadata(null, null, null, null, null, null, null, null, null);
    }
}
