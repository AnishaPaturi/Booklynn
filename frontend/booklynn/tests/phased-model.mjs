import assert from "node:assert/strict";
import test from "node:test";
import JSZip from "jszip";
import {
  DEFAULT_READER_PREFERENCES,
  PAPER_THEMES,
  getContrastRatio,
  resolveFontFamily,
} from "../src/phased/defaults.ts";
import {
  buildEpubCfi,
  computeEbookProgressPercentage,
  estimateRemainingReading,
  findSliceForCharOffset,
  paginateChapter,
  parseEpubCfi,
} from "../src/phased/readingMath.ts";
import { parseEpubBytesOffline } from "../src/phased/clientEpub.ts";

test("Phase D paper themes meet WCAG AA contrast requirements", () => {
  for (const [id, theme] of Object.entries(PAPER_THEMES)) {
    const ratio = getContrastRatio(theme.bg, theme.text);
    assert.ok(
      ratio >= 4.5,
      `Paper theme ${id} contrast ratio ${ratio} must be >= 4.5`,
    );
  }
  assert.equal(resolveFontFamily(DEFAULT_READER_PREFERENCES.fontFamily), "ReaderNewsreader");
  assert.equal(resolveFontFamily("EB Garamond"), "ReaderGaramond");
  assert.equal(resolveFontFamily("Lora"), "ReaderLora");
  assert.equal(resolveFontFamily("Literata"), "ReaderLiterata");
});

test("EPUB CFI roundtrip and font-resize logical anchor preservation", () => {
  const cfi = buildEpubCfi(4, 1280);
  assert.deepEqual(parseEpubCfi(cfi), { chapterIndex: 4, charOffset: 1280 });
  assert.equal(parseEpubCfi(null), null);

  const chapter = {
    index: 0,
    href: "ch1.xhtml",
    title: "Chapter I",
    html: "<p>Long opening</p>",
    plainText: Array.from(
      { length: 24 },
      (_, i) =>
        `Paragraph ${i + 1}: In the quiet library of the manor, marginalia preserved the exact reader anchor across layout shifts.`,
    ).join("\n\n"),
    wordCount: 408,
  };

  const smallSlices = paginateChapter(chapter, 16, 1.5, 420, 680, 24);
  const largeSlices = paginateChapter(chapter, 26, 1.9, 420, 680, 24);
  assert.ok(largeSlices.length > smallSlices.length);

  const anchorOffset = 900;
  const smallIdx = findSliceForCharOffset(smallSlices, anchorOffset);
  const largeIdx = findSliceForCharOffset(largeSlices, anchorOffset);
  assert.ok(smallSlices[smallIdx].charEnd >= anchorOffset);
  assert.ok(largeSlices[largeIdx].charEnd >= anchorOffset);

  const pct = computeEbookProgressPercentage([chapter], 0, 1200);
  assert.ok(pct > 25 && pct < 80);
});

test("Reading speed estimation refuses fabricated estimates without history", () => {
  const noHistory = estimateRemainingReading([], "b1", 20, 1500, 12000, 300, 60);
  assert.equal(noHistory.hasReliableEstimate, false);
  assert.equal(noHistory.wordsPerMinute, null);
  assert.equal(noHistory.bookMinutesLeft, null);

  const withHistory = estimateRemainingReading(
    [
      {
        id: "s1",
        book_id: "b1",
        reading_format: "EPUB",
        started_at: "2026-01-01T10:00:00Z",
        active_seconds: 1200,
        pages_read: 18,
        chapters_completed: 1,
        start_progress: 10,
        end_progress: 30,
        status: "COMPLETED",
      },
    ],
    "b1",
    30,
    1200,
    14000,
    300,
    90,
  );
  assert.equal(withHistory.hasReliableEstimate, true);
  assert.ok((withHistory.pagesPerHour ?? 0) > 40);
  assert.ok((withHistory.bookMinutesLeft ?? 0) > 10);
});

test("Offline DRM-free EPUB parser extracts chapters, TOC, and rejects DRM", async () => {
  const zip = new JSZip();
  zip.file("mimetype", "application/epub+zip");
  zip.file(
    "META-INF/container.xml",
    `<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>`,
  );
  zip.file(
    "OEBPS/content.opf",
    `<?xml version="1.0" encoding="utf-8"?>
    <package xmlns="http://www.idpf.org/2007/opf" version="3.0">
      <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
        <dc:title>Archive Test</dc:title>
        <dc:creator>L. Reader</dc:creator>
        <dc:language>en</dc:language>
      </metadata>
      <manifest>
        <item id="ch1" href="ch1.xhtml" media-type="application/xhtml+xml"/>
      </manifest>
      <spine><itemref idref="ch1"/></spine>
    </package>`,
  );
  zip.file(
    "OEBPS/ch1.xhtml",
    `<html><head><title>First Light</title></head><body><h1>First Light</h1><p>Parchment and ink await.</p></body></html>`,
  );

  const bytes = await zip.generateAsync({ type: "uint8array" });
  const parsed = await parseEpubBytesOffline(bytes, "book-1", "file-1", "Fallback", "Unknown");
  assert.equal(parsed.drmProtected, false);
  assert.equal(parsed.title, "Archive Test");
  assert.equal(parsed.author, "L. Reader");
  assert.equal(parsed.totalChapters, 1);
  assert.ok(parsed.chapters[0].plainText.includes("Parchment and ink await."));

  zip.file("META-INF/rights.xml", "<rights/>");
  const drmBytes = await zip.generateAsync({ type: "uint8array" });
  const blocked = await parseEpubBytesOffline(drmBytes, "book-1", "file-2", "Locked", "Unknown");
  assert.equal(blocked.drmProtected, true);
  assert.equal(blocked.chapters.length, 0);
});
