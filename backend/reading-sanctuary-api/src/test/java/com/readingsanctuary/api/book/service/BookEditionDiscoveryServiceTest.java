package com.readingsanctuary.api.book.service;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;

import com.fasterxml.jackson.databind.ObjectMapper;

class BookEditionDiscoveryServiceTest {
    @Test
    void keepsEditionIdentifiersAndArtworkTogetherAndRejectsUnrelatedResults() throws Exception {
        var fixture = new ObjectMapper().readTree("""
                {"items": [
                  {"id": "paperback", "volumeInfo": {
                    "title": "The Test Book", "authors": ["Sample Writer"], "pageCount": 120,
                    "industryIdentifiers": [{"type": "ISBN_13", "identifier": "9780306406157"}],
                    "imageLinks": {"large": "https://unrelated.example/cover",
                      "thumbnail": "http://books.google.com/books/content?id=paperback"}
                  }},
                  {"id": "hardback", "volumeInfo": {
                    "title": "The Test Book", "authors": ["Sample Writer"], "pageCount": 134,
                    "imageLinks": {"large": "https://books.google.com.evil.example/books/content?id=hardback"}
                  }},
                  {"id": "wrong-author", "volumeInfo": {"title": "The Test Book", "authors": ["Different Person"]}}
                ]}
                """);

        var editions = BookEditionDiscoveryService.parseEditions(fixture,
                new BookEditionDiscoveryService.Query("the test book", "sample writer"));

        assertThat(editions).hasSize(2);
        assertThat(editions.getFirst().editionId()).isEqualTo("paperback");
        assertThat(editions.getFirst().isbn13()).isEqualTo("9780306406157");
        assertThat(editions.getFirst().coverUrl()).isEqualTo("https://books.google.com/books/content?id=paperback");
        assertThat(editions.getLast().pages()).isEqualTo(134);
        assertThat(editions.getLast().coverUrl()).isNull();
        assertThat(editions.getLast().isbn13()).isNull();
    }
}
