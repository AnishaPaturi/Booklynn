package com.readingsanctuary.api.activity;

import java.time.DateTimeException;
import java.time.Instant;
import java.time.LocalDate;
import java.time.YearMonth;
import java.util.List;
import java.util.UUID;

import jakarta.validation.Valid;
import jakarta.validation.constraints.*;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/v1/reading-activity")
public class ReadingActivityController {

    private final ReadingActivityService service;

    public ReadingActivityController(ReadingActivityService service) {
        this.service = service;
    }

    @PostMapping("/sync")
    public SyncResult sync(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody ActivityBatch batch) {
        return service.record(UUID.fromString(jwt.getSubject()), batch);
    }

    @GetMapping("/events")
    public List<ActivityRow> events(@AuthenticationPrincipal Jwt jwt,
            @RequestParam LocalDate from, @RequestParam LocalDate through,
            @RequestParam(defaultValue = "0") int offset) {
        return service.events(UUID.fromString(jwt.getSubject()), from, through, offset);
    }

    public record ActivityRow(UUID eventId, LocalDate day, String kind, UUID bookId, String label,
            UUID fileId, String location, Instant timestamp, int seconds, Integer coveragePercent) {}


    @GetMapping("/daily")
    public Day daily(@AuthenticationPrincipal Jwt jwt, @RequestParam LocalDate date) {
        return service.days(UUID.fromString(jwt.getSubject()), date, 1).getFirst();
    }

    @GetMapping("/weekly")
    public List<Day> weekly(@AuthenticationPrincipal Jwt jwt, @RequestParam LocalDate startDate) {
        return service.days(UUID.fromString(jwt.getSubject()), startDate, 7);
    }

    @GetMapping({"/monthly", "/calendar"})
    public List<Day> monthly(@AuthenticationPrincipal Jwt jwt, @RequestParam int year, @RequestParam int month) {
        try {
            var period = YearMonth.of(year, month);
            return service.days(UUID.fromString(jwt.getSubject()), period.atDay(1), period.lengthOfMonth());
        } catch (DateTimeException ex) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid month");
        }
    }

    public enum ActivityType { READING, LISTENING }
    public enum PageFormat { PDF, EPUB }

    public record ActivityBatch(
            @NotBlank @Size(max = 64) String timezone,
            @Size(max = 500) List<@NotNull @Valid PageEvent> pages,
            @Size(max = 500) List<@NotNull @Valid ChapterEvent> chapters,
            @Size(max = 500) List<@NotNull @Valid SessionEvent> sessions) {
        public ActivityBatch {
            pages = pages == null ? List.of() : pages;
            chapters = chapters == null ? List.of() : chapters;
            sessions = sessions == null ? List.of() : sessions;
        }
    }

    public record PageEvent(@NotNull UUID eventId, @NotNull UUID bookId, @NotNull UUID fileId,
            @NotNull PageFormat format, @NotBlank @Size(max = 512) String location,
            @NotNull Instant observedAt, @Min(5) @Max(86400) int activeSeconds) {}

    public record ChapterEvent(@NotNull UUID eventId, @NotNull UUID audiobookId, @NotNull UUID chapterId,
            @NotNull Instant completedAt, @Positive long coveredContentMillis) {}

    public record SessionEvent(@NotNull UUID eventId, @NotNull UUID bookId, @NotNull ActivityType kind,
            @NotNull Instant startedAt, @NotNull Instant endedAt, @Min(1) @Max(86400) int durationSeconds) {}

    public record SyncResult(int pagesInserted, int chaptersInserted, int sessionsInserted) {}
    public record Day(LocalDate date, long pagesRead, long epubLocations, long chaptersListened,
            long readingTimeSeconds, long listeningTimeSeconds) {}
}
