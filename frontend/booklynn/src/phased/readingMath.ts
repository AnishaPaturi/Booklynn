import type { EbookChapter, ReadingLocationAnchor, ReadingSessionRecord } from "./types";

export type PaginatedSlice = {
  pageIndex: number; // 0-based within chapter
  charStart: number;
  charEnd: number;
  paragraphs: string[];
};

/**
 * Deterministic, responsive pagination of chapter plain text into virtual pages
 * scaled by font size, line spacing, and viewport dimensions.
 * Never alters canonical charOffset / CFI anchors when font size or layout changes!
 */
export function paginateChapter(
  chapter: EbookChapter,
  fontSize: number,
  lineSpacing: number,
  pageWidth: number,
  pageHeight: number,
  margins: number,
): PaginatedSlice[] {
  const text = chapter.plainText || "";
  if (!text.trim()) {
    return [{ pageIndex: 0, charStart: 0, charEnd: 0, paragraphs: ["(Empty section)"] }];
  }

  const usableW = Math.max(220, pageWidth - margins * 2);
  const usableH = Math.max(260, pageHeight - 48);
  const avgCharW = fontSize * 0.53;
  const lineH = fontSize * lineSpacing;
  const charsPerLine = Math.max(22, Math.floor(usableW / avgCharW));
  const linesPerPage = Math.max(8, Math.floor(usableH / lineH));
  const budgetLines = Math.max(7, linesPerPage - 1);

  const rawParas = text.split(/\n\n+/);
  const slices: PaginatedSlice[] = [];
  let curParas: string[] = [];
  let curLines = 0;
  let pageStart = 0;
  let cursor = 0;

  for (const p of rawParas) {
    const trimmed = p.trim();
    if (!trimmed) {
      cursor += p.length + 2;
      continue;
    }
    const pLines = Math.max(1, Math.ceil(trimmed.length / charsPerLine)) + 0.65;

    if (pLines > budgetLines) {
      // Split very long paragraph into sentence-aware chunks
      if (curParas.length > 0) {
        slices.push({
          pageIndex: slices.length,
          charStart: pageStart,
          charEnd: cursor,
          paragraphs: curParas,
        });
        curParas = [];
        curLines = 0;
        pageStart = cursor;
      }
      const approxMaxChars = Math.max(240, Math.floor(charsPerLine * (budgetLines - 1)));
      let offset = 0;
      while (offset < trimmed.length) {
        let end = Math.min(trimmed.length, offset + approxMaxChars);
        if (end < trimmed.length) {
          const space = trimmed.lastIndexOf(" ", end);
          if (space > offset + approxMaxChars * 0.5) end = space;
        }
        const chunk = trimmed.slice(offset, end).trim();
        if (chunk) {
          slices.push({
            pageIndex: slices.length,
            charStart: cursor + offset,
            charEnd: cursor + end,
            paragraphs: [chunk],
          });
        }
        offset = end + 1;
      }
      cursor += p.length + 2;
      pageStart = cursor;
      continue;
    }

    if (curLines + pLines > budgetLines && curParas.length > 0) {
      slices.push({
        pageIndex: slices.length,
        charStart: pageStart,
        charEnd: cursor,
        paragraphs: curParas,
      });
      curParas = [];
      curLines = 0;
      pageStart = cursor;
    }
    curParas.push(trimmed);
    curLines += pLines;
    cursor += p.length + 2;
  }

  if (curParas.length > 0 || slices.length === 0) {
    slices.push({
      pageIndex: slices.length,
      charStart: pageStart,
      charEnd: text.length,
      paragraphs: curParas.length ? curParas : [text],
    });
  }
  return slices;
}

export function findSliceForCharOffset(
  slices: PaginatedSlice[],
  charOffset: number,
): number {
  if (!slices.length) return 0;
  for (let i = 0; i < slices.length; i++) {
    if (charOffset <= slices[i].charEnd) return i;
  }
  return slices.length - 1;
}

export function buildEpubCfi(chapterIndex: number, charOffset: number): string {
  return `epubcfi(/6/${(chapterIndex + 1) * 2}!/4/1:${Math.max(0, Math.round(charOffset))})`;
}

export function parseEpubCfi(cfi?: string | null): { chapterIndex: number; charOffset: number } | null {
  if (!cfi) return null;
  const m = cfi.match(/\/6\/(\d+)!\/4\/1:(\d+)/);
  if (!m) return null;
  return {
    chapterIndex: Math.max(0, Math.floor(Number(m[1]) / 2) - 1),
    charOffset: Math.max(0, Number(m[2])),
  };
}

export function computeEbookProgressPercentage(
  chapters: EbookChapter[],
  chapterIndex: number,
  charOffset: number,
): number {
  if (!chapters.length) return 0;
  const totalChars = chapters.reduce((s, ch) => s + Math.max(1, ch.plainText.length), 0);
  let before = 0;
  for (let i = 0; i < Math.min(chapterIndex, chapters.length); i++) {
    before += Math.max(1, chapters[i].plainText.length);
  }
  const curLen = chapters[chapterIndex]?.plainText.length || 1;
  const clamped = Math.max(0, Math.min(curLen, charOffset));
  return Number(Math.min(100, ((before + clamped) / Math.max(1, totalChars)) * 100).toFixed(2));
}

export function estimateRemainingReading(
  sessions: ReadingSessionRecord[],
  bookId: string,
  progressPercentage: number,
  chapterWordsRemaining: number,
  totalWordsRemaining: number,
  totalPages?: number,
  currentPage?: number,
): {
  hasReliableEstimate: boolean;
  wordsPerMinute: number | null;
  pagesPerHour: number | null;
  chapterMinutesLeft: number | null;
  bookMinutesLeft: number | null;
  estimatedCompletionDate: string | null;
} {
  const valid = sessions.filter(
    (s) => s.active_seconds >= 30 && (s.pages_read > 0 || s.end_progress > s.start_progress),
  );
  const bookSessions = valid.filter((s) => s.book_id === bookId);
  const pool = bookSessions.length >= 1 ? bookSessions : valid;
  if (!pool.length) {
    return {
      hasReliableEstimate: false,
      wordsPerMinute: null,
      pagesPerHour: null,
      chapterMinutesLeft: null,
      bookMinutesLeft: null,
      estimatedCompletionDate: null,
    };
  }
  const totalSec = pool.reduce((sum, s) => sum + s.active_seconds, 0);
  const totalPagesRead = pool.reduce((sum, s) => sum + s.pages_read, 0);
  const totalPctDelta = pool.reduce(
    (sum, s) => sum + Math.max(0, Number(s.end_progress || 0) - Number(s.start_progress || 0)),
    0,
  );
  if (totalSec < 60) {
    return {
      hasReliableEstimate: false,
      wordsPerMinute: null,
      pagesPerHour: null,
      chapterMinutesLeft: null,
      bookMinutesLeft: null,
      estimatedCompletionDate: null,
    };
  }
  const pagesPerHour =
    totalPagesRead >= 2 ? Number(((totalPagesRead * 3600) / totalSec).toFixed(1)) : null;

  let bookMinutesLeft: number | null = null;
  let wordsPerMinute: number | null = null;
  if (totalWordsRemaining > 0 && totalPctDelta > 0.2) {
    // Estimate WPM conservatively bounded between 120 and 380 wpm
    const pctPerMin = totalPctDelta / (totalSec / 60);
    const remainingPct = Math.max(0, 100 - progressPercentage);
    bookMinutesLeft = Math.max(1, Math.round(remainingPct / pctPerMin));
    wordsPerMinute = Math.max(120, Math.min(380, Math.round(totalWordsRemaining / Math.max(1, bookMinutesLeft))));
  } else if (pagesPerHour && totalPages && currentPage != null) {
    const remPages = Math.max(0, totalPages - currentPage);
    bookMinutesLeft = Math.max(1, Math.round((remPages / pagesPerHour) * 60));
  }

  const chapterMinutesLeft =
    wordsPerMinute && chapterWordsRemaining > 0
      ? Math.max(1, Math.round(chapterWordsRemaining / wordsPerMinute))
      : null;

  let estimatedCompletionDate: string | null = null;
  if (bookMinutesLeft != null) {
    const avgDailyMin = Math.max(15, Math.round(totalSec / 60 / Math.max(1, pool.length)));
    const days = Math.max(1, Math.ceil(bookMinutesLeft / avgDailyMin));
    const dt = new Date(Date.now() + days * 86400000);
    estimatedCompletionDate = dt.toISOString().slice(0, 10);
  }

  return {
    hasReliableEstimate: bookMinutesLeft != null || pagesPerHour != null,
    wordsPerMinute,
    pagesPerHour,
    chapterMinutesLeft,
    bookMinutesLeft,
    estimatedCompletionDate,
  };
}

export function anchorDisplayLabel(anchor: ReadingLocationAnchor): string {
  if (anchor.format === "PDF" || anchor.format === "PHYSICAL") {
    return `Page ${anchor.pageNumber || 1}${anchor.totalPages ? ` of ${anchor.totalPages}` : ""}`;
  }
  return `${anchor.chapterTitle || `Chapter ${anchor.chapterIndex + 1}`} · ${Math.round(anchor.progressPercentage)}%`;
}
