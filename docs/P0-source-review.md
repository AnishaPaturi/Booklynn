# Booklynn P0 source review

This review covers local code paths. Runtime acceptance remains open.

| Area | Implementation reviewed | Verification still needed |
| --- | --- | --- |
| Shelf rendering and isolation | Decorated empty shelves, snapshot retries, ownership checks on images and reader jobs | Switch accounts during capture and retry a failed render |
| Widget synchronization | Library and activity listeners, foreground refresh, local activity fallback, streak and calendar publication | Compare all widgets after midnight, offline activity and sign-out |
| Reader position | EPUB global locations, final spine check, theme anchor restoration and PDF page correction | Reopen old records and toggle themes around chapter boundaries |
| Duplicate books | Group compatible editions for display while retaining source IDs and files | Import conflicting editions and multiple audio tracks |
| History | Shelf aliases, per-file ownership, canonical reading positions and track matching | Resume each format after a sync and open older shelf links |
| Standard speech | Playback ownership and resume offsets | Interrupt playback with calls and screen lock |
| Highlighting | EPUB text ranges across nodes and PDF text fragments | Check split words, columns and scanned documents without text |
| Advancement | Narration units drive section and page navigation | Cross chapter and page boundaries while following speech |
| Multi-voice | Cast selection, synthesis reuse, prefetch, device fallback and independent offline cancellation | Simulate provider failure and switch voices during playback |
| Controls | Progress, follow, retry and media metadata | Check lock screen artwork and controls on a physical iPhone |
| Source audit | Dart formatting and Git whitespace checks | Flutter analysis, tests, native compilation and device checks remain deferred |

Grouping leaves backend records intact. Ambiguous matches can remain separate. Corrections require usable page counts or a recoverable EPUB location. No bulk rewrite guesses missing positions. Generated audio highlighting can be approximate without word timestamps. Widget refresh timing depends on iOS.
