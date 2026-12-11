package com.readingsanctuary.api.book.service;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;

import com.fasterxml.jackson.databind.ObjectMapper;

class BookEditionDiscoveryServiceTest {
    @Test
    void keepsEditionIdentifiersAndArtworkTogetherAndRejectsUnrelatedResults() throws Exception {
        var fixture = new ObjectMapper().readTree("""
                {"docs": [
                  {"key": "/books/OL101M", "title": "The Test Book",
                    "author_name": ["Sample Writer"], "number_of_pages_median": 120,
                    "isbn": ["9780306406157", "0306406152"],
                    "publisher": ["A Test Press"], "publish_date": ["2025-01-12"]},
                  {"key": "/books/OL102M", "title": "The Test Book",
                    "author_name": ["Sample Writer"], "number_of_pages_median": 134},
                  {"key": "/works/OL103W", "title": "The Test Book", "author_name": ["Sample Writer"]},
                  {"key": "/books/OL104M", "title": "The Test Book", "author_name": ["Different Person"]}
                ]}
                """);

        var editions = BookEditionDiscoveryService.parseEditions(fixture,
                new BookEditionDiscoveryService.Query("the test book", "sample writer"));

        assertThat(editions).hasSize(2);
        assertThat(editions.getFirst().editionId()).isEqualTo("OL101M");
        assertThat(editions.getFirst().isbn13()).isEqualTo("9780306406157");
        assertThat(editions.getFirst().isbn10()).isEqualTo("0306406152");
        assertThat(editions.getFirst().coverUrl()).isEqualTo("https://covers.openlibrary.org/b/olid/OL101M-L.jpg?default=false");
        assertThat(editions.getLast().pages()).isEqualTo(134);
        assertThat(editions.getLast().coverUrl()).contains("/OL102M-L.jpg");
        assertThat(editions.getLast().isbn13()).isNull();
    }
}
