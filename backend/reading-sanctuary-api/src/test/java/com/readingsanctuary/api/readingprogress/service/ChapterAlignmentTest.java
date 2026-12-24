package com.readingsanctuary.api.readingprogress.service;

import java.util.List;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;
import static com.readingsanctuary.api.readingprogress.service.ChapterAlignment.*;

class ChapterAlignmentTest {
    private final List<Chapter> audio = List.of(
            new Chapter("39", 100000, 190000),
            new Chapter("40", 190000, 280000));
    private final List<Chapter> pdf = List.of(
            new Chapter("39", 320, 330),
            new Chapter("40", 330, 340));

    @Test void mapsHalfwayThroughChapter() {
        var position = locate(audio, 145000).orElseThrow();
        assertEquals("39", position.canonicalId());
        assertEquals(325L, project(pdf, position).orElseThrow().longValue());
    }

    @Test void mapsShortChapterTransitionImmediately() {
        var position = locate(audio, 190000).orElseThrow();
        assertEquals("40", position.canonicalId());
        assertEquals(330L, project(pdf, position).orElseThrow().longValue());
    }

    @Test void supportsReverseMapping() {
        assertEquals(145000L, project(audio, locate(pdf, 325).orElseThrow())
                .orElseThrow().longValue());
    }

    @Test void missingAndAmbiguousMappingsAreNotGuessed() {
        assertTrue(locate(audio, 99999).isEmpty());
        assertTrue(project(pdf, new Position("41", 0)).isEmpty());
        assertTrue(project(List.of(new Chapter("39", 1, 2),
                new Chapter("39", 3, 4)), new Position("39", 0)).isEmpty());
        assertTrue(locate(List.of(new Chapter("39", 1, 5),
                new Chapter("40", 3, 6)), 4).isEmpty());
    }

    @Test void invalidCoordinatesAreRejected() {
        assertThrows(IllegalArgumentException.class, () -> new Chapter("39", 5, 5));
        assertThrows(IllegalArgumentException.class, () -> new Position("39", Double.NaN));
        assertThrows(IllegalArgumentException.class, () -> new Position("39", 1));
    }
}
