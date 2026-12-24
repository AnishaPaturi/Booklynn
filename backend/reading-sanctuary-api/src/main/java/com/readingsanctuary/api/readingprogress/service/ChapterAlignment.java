package com.readingsanctuary.api.readingprogress.service;

import java.util.List;
import java.util.Optional;
import java.util.Objects;

/** Maps positions only between explicitly aligned chapters of the same work.
 * Coordinates use native units (milliseconds, page offsets or text offsets).
 */
public final class ChapterAlignment {
    private ChapterAlignment() {}

    public record Chapter(String canonicalId, long start, long endExclusive) {
        public Chapter {
            Objects.requireNonNull(canonicalId);
            if (canonicalId.isBlank() || start < 0 || endExclusive <= start) {
                throw new IllegalArgumentException("Invalid chapter anchor");
            }
        }
    }

    public record Position(String canonicalId, double fraction) {
        public Position {
            Objects.requireNonNull(canonicalId);
            if (canonicalId.isBlank() || !Double.isFinite(fraction)
                    || fraction < 0 || fraction >= 1) {
                throw new IllegalArgumentException("Invalid chapter position");
            }
        }
    }

    public static Optional<Position> locate(List<Chapter> chapters, long coordinate) {
        var matches = chapters.stream()
                .filter(c -> coordinate >= c.start() && coordinate < c.endExclusive())
                .toList();
        if (matches.size() != 1) return Optional.empty();
        var chapter = matches.getFirst();
        return Optional.of(new Position(chapter.canonicalId(),
                Math.min(Math.nextDown(1.0),
                    (double) (coordinate - chapter.start()) /
                    (chapter.endExclusive() - chapter.start()))));
    }

    public static Optional<Long> project(List<Chapter> chapters, Position position) {
        var matches = chapters.stream()
                .filter(c -> c.canonicalId().equals(position.canonicalId()))
                .toList();
        if (matches.size() != 1) return Optional.empty();
        var chapter = matches.getFirst();
        long offset = (long) Math.floor(position.fraction() *
                (chapter.endExclusive() - chapter.start()));
        return Optional.of(chapter.start() +
                Math.min(offset, chapter.endExclusive() - chapter.start() - 1));
    }
}
