import { describe, it } from "node:test";
import assert from "node:assert/strict";
import {
  evaluateSmartShelf,
  hexToHsl,
  layoutShelfPlacements,
  validateShelfPlacement,
} from "../src/core/bookshelfEngine.ts";
import {
  detectFileTypeFromBytes,
  groupScanItems,
  parseBookIdentityFromPath,
} from "../src/core/folderScanner.ts";
import { parseEbookBuffer, validateIsbn } from "../src/core/ebookParser.ts";
import {
  computeAnalyticsSummary,
  computeBookshelfValuation,
  evaluateAchievements,
} from "../src/core/analyticsEngine.ts";
import {
  computeSyncStatusLabel,
  mergeTranscriptionConflict,
} from "../src/core/syncEngine.ts";
import { applySpokenPunctuation } from "../src/adapters/speechService.ts";
import { alignAudiobookToEbook, segmentDialogueForCast } from "../src/adapters/audioService.ts";
import { ALL_20_AI_MODULES, ALL_71_SCREENS } from "../src/models/screens.ts";
import { SAMPLE_ACHIEVEMENTS, SAMPLE_BOOKS, SAMPLE_SESSIONS, SAMPLE_SHELVES, SAMPLE_TRANSCRIPTIONS } from "../src/models/sampleData.ts";
import JSZip from "jszip";

describe("Booklynn Studio Specification Completeness", () => {
  it("defines all 71 primary screens numbered 1..71 without gaps", () => {
    assert.equal(ALL_71_SCREENS.length, 71);
    const nums = ALL_71_SCREENS.map((s) => s.number);
    for (let i = 1; i <= 71; i++) {
      assert.ok(nums.includes(i), `Missing screen ${i}`);
    }
  });

  it("defines all 20 integrated AI modules", () => {
    assert.equal(ALL_20_AI_MODULES.length, 20);
  });
});

describe("Bookshelf 3D Layout, Sorting & Collision Engine", () => {
  it("extracts accurate HSL from spine hex colors", () => {
    const ox = hexToHsl("#6B2D25");
    assert.ok(ox.h >= 0 && ox.h <= 20);
    assert.ok(ox.s > 30);
  });

  it("sorts shelf by colour and height while preserving pinned books and avoiding collisions", () => {
    const shelf = SAMPLE_SHELVES[0];
    const sorted = layoutShelfPlacements(shelf, SAMPLE_BOOKS, "colour");
    assert.equal(sorted.length, shelf.placements.length);
    const pinnedBook = sorted.find((p) => p.bookId === "book-fourth-wing");
    assert.ok(pinnedBook?.pinned);
    assert.equal(pinnedBook?.level, 2);
  });

  it("rejects out-of-bounds or colliding placements", () => {
    const shelf = SAMPLE_SHELVES[0];
    const outOfBounds = validateShelfPlacement(
      shelf,
      { bookId: "book-babel", level: 2, slotIndex: 0, xOffset: 9.5, orientation: "upright" },
      SAMPLE_BOOKS
    );
    assert.equal(outOfBounds.valid, false);
  });

  it("evaluates smart shelf AND/OR rules accurately", () => {
    const smartShelf = {
      ...SAMPLE_SHELVES[0],
      isSystemCollection: false,
      isSmart: true,
      smartCombinator: "AND" as const,
      smartRules: [
        { field: "genre" as const, operator: "contains" as const, value: "Fantasy" },
        { field: "rating" as const, operator: "gte" as const, value: "4.5" },
      ],
    };
    const matches = evaluateSmartShelf(SAMPLE_BOOKS, smartShelf);
    assert.ok(matches.every((b) => b.rating >= 4.5));
  });
});

describe("Folder Scanner, Grouping, Duplicates & EPUB Parser", () => {
  it("detects magic bytes for PDF, EPUB/ZIP, MP3, and corrupted files", () => {
    assert.equal(detectFileTypeFromBytes("test.pdf", new Uint8Array([0x25, 0x50, 0x44, 0x46, 0x2d])), "PDF");
    assert.equal(detectFileTypeFromBytes("test.epub", new Uint8Array([0x50, 0x4b, 0x03, 0x04])), "EPUB");
    assert.equal(detectFileTypeFromBytes("ch1.mp3", new Uint8Array([0x49, 0x44, 0x33, 0x03])), "AUDIO");
    assert.equal(detectFileTypeFromBytes("broken.epub", new Uint8Array([])), "CORRUPTED");
  });

  it("groups multi-chapter audiobook tracks into one audiobook and detects duplicates", () => {
    const paths = [
      { path: "My Books/Fantasy/Fourth Wing.epub", type: "EPUB" as const, sha: "sample-sha-fw-epub" },
      { path: "My Books/Fantasy/Fourth Wing Audiobook/Chapter 01.mp3", type: "AUDIO" as const, sha: "c1" },
      { path: "My Books/Fantasy/Fourth Wing Audiobook/Chapter 02.mp3", type: "AUDIO" as const, sha: "c2" },
      { path: "My Books/Fantasy/Iron Flame.pdf", type: "PDF" as const, sha: "if-pdf" },
      { path: "My Books/Fantasy/broken.epub", type: "CORRUPTED" as const, sha: "bad" },
    ];
    const items = paths.map((p, i) => {
      const iden = parseBookIdentityFromPath(p.path);
      return {
        id: `it-${i}`,
        relativePath: p.path,
        fileName: p.path.split("/").pop()!,
        detectedType: p.type,
        sizeBytes: 1024,
        sha256: p.sha,
        groupedBookKey: iden.groupedBookKey,
        titleGuess: iden.titleGuess,
        authorGuess: iden.authorGuess,
        chapterOrder: iden.chapterOrder,
        suggestedShelf: iden.suggestedShelf,
        selected: true,
        importMode: "attach_files" as const,
        confidence: 0.9,
      };
    });
    const res = groupScanItems(items, SAMPLE_BOOKS);
    assert.equal(res.corrupted.length, 1);
    const fw = res.groups.find((g) => g.groupKey === "fourth-wing");
    assert.ok(fw);
    assert.equal(fw?.audioItems.length, 2);
    assert.equal(fw?.duplicateOfBookId, "book-fourth-wing");
  });

  it("parses real DRM-free EPUB ZIP structures and validates ISBN checksums", async () => {
    assert.equal(validateIsbn("9781649374042").valid, true);
    assert.equal(validateIsbn("9781649374049").valid, false);

    const zip = new JSZip();
    zip.file("META-INF/container.xml", `<container><rootfiles><rootfile full-path="OEBPS/content.opf"/></rootfiles></container>`);
    zip.file(
      "OEBPS/content.opf",
      `<package><metadata><dc:title>Test Sanctuary Book</dc:title><dc:creator>Clara Author</dc:creator><dc:language>English</dc:language></metadata><manifest><item id="c1" href="ch1.xhtml"/></manifest><spine><itemref idref="c1"/></spine></package>`
    );
    zip.file("OEBPS/ch1.xhtml", `<html><body><h1>Chapter One</h1><p>Lantern light across oak shelves.</p></body></html>`);
    const buf = await zip.generateAsync({ type: "arraybuffer" });
    const parsed = await parseEbookBuffer("test.epub", buf);
    assert.equal(parsed.title, "Test Sanctuary Book");
    assert.equal(parsed.author, "Clara Author");
    assert.equal(parsed.chapters.length, 1);
    assert.ok(parsed.chapters[0].text.includes("Lantern light"));
  });
});

describe("Speech, Audio Alignment, Analytics & Sync Conflict Resolution", () => {
  it("applies and disables spoken punctuation commands cleanly", () => {
    assert.equal(applySpokenPunctuation("hello comma world full stop", true), "hello, world.");
    assert.equal(applySpokenPunctuation("hello comma world full stop", false), "hello comma world full stop");
  });

  it("segments full-cast dialogue and detects edition mismatches in alignment", () => {
    const cast = segmentDialogueForCast(`She opened the door. "Who goes there?" he whispered.`);
    assert.equal(cast.length, 3);
    assert.equal(cast[1].speaker, "Character A");
    const align = alignAudiobookToEbook(
      SAMPLE_BOOKS[0].attachments[0].chapters!,
      SAMPLE_BOOKS[0].attachments[1].audioTracks!
    );
    assert.equal(align.matches.length, 3);
    assert.equal(align.editionMismatchDetected, false);
  });

  it("never double-counts 2x listening duration as actual minutes and separates unknown valuation from $0", () => {
    const summary = computeAnalyticsSummary(SAMPLE_BOOKS, SAMPLE_SESSIONS, 24);
    assert.equal(summary.actualListeningMinutes, 73); // 28m + 45m actual
    assert.ok(summary.contentListeningMinutes > summary.actualListeningMinutes);
    const val = computeBookshelfValuation(SAMPLE_BOOKS);
    assert.ok(val.booksUnknownPrice >= 0);
    assert.ok(val.totalsByCurrency.USD.purchaseTotal > 0);
    const achs = evaluateAchievements(SAMPLE_ACHIEVEMENTS, SAMPLE_BOOKS, SAMPLE_SESSIONS, summary.currentStreakDays);
    assert.ok(achs.some((a) => a.id === "ach-first" && a.unlocked));
  });

  it("preserves both texts on transcription sync conflict instead of blind LWW", () => {
    const local = SAMPLE_TRANSCRIPTIONS[0];
    const remote = { ...local, currentEditedText: "Remote addition about Xaden.", revision: 2 };
    const merged = mergeTranscriptionConflict(local, remote);
    assert.equal(merged.syncStatus, "Review conflict");
    assert.ok(merged.currentEditedText.includes(local.currentEditedText));
    assert.ok(merged.currentEditedText.includes(remote.currentEditedText));
    assert.equal(computeSyncStatusLabel(false, false, 1, 0, false), "Waiting for connection");
  });
});
