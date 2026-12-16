import type {
  AchievementRecord,
  PersonalBook,
  PlantGrowthStage,
  ReadingSessionRecord,
} from "../models/types";

export interface AnalyticsSummary {
  booksCompleted: number;
  pagesRead: number;
  actualReadingMinutes: number;
  actualListeningMinutes: number;
  contentListeningMinutes: number;
  chaptersHeard: number;
  currentStreakDays: number;
  longestStreakDays: number;
  activeDaysCount: number;
  averageReadingPagesPerHour: number;
  formatDistribution: Record<string, number>;
  plantStage: PlantGrowthStage;
  readingPersonality: { title: string; subtitle: string; basis: string };
}

export function computeAnalyticsSummary(
  books: PersonalBook[],
  sessions: ReadingSessionRecord[],
  annualGoal: number
): AnalyticsSummary {
  const activeBooks = books.filter((b) => b.readingStatus !== "REMOVED");
  const completed = activeBooks.filter((b) => b.readingStatus === "COMPLETED");

  let pagesRead = 0;
  let readingSec = 0;
  let listeningSec = 0;
  let contentListeningSec = 0;
  let chaptersHeard = 0;
  const activeDaysSet = new Set<string>();

  for (const s of sessions) {
    const dayKey = s.startedAt.slice(0, 10);
    activeDaysSet.add(dayKey);
    if (s.kind === "reading") {
      readingSec += s.actualDurationSeconds;
      pagesRead += s.pagesDelta;
    } else if (s.kind === "listening") {
      // Actual listening time tracked separately from 2x content duration
      listeningSec += s.actualDurationSeconds;
      contentListeningSec += s.contentDurationSeconds;
      chaptersHeard += s.chaptersCompleted;
    } else if (s.kind === "read_along") {
      // Split once without double-counting combined active time
      readingSec += Math.round(s.actualDurationSeconds * 0.5);
      listeningSec += Math.round(s.actualDurationSeconds * 0.5);
      contentListeningSec += s.contentDurationSeconds;
      pagesRead += s.pagesDelta;
      chaptersHeard += s.chaptersCompleted;
    }
  }

  const sortedDays = Array.from(activeDaysSet).sort();
  let longest = 0;
  let run = 0;
  let prevMs = 0;
  for (const d of sortedDays) {
    const ms = Date.parse(`${d}T00:00:00Z`);
    if (prevMs && ms - prevMs === 86400000) run++;
    else run = 1;
    longest = Math.max(longest, run);
    prevMs = ms;
  }

  const formatDistribution: Record<string, number> = { Ebook: 0, Audiobook: 0, Physical: 0 };
  for (const b of activeBooks) {
    if (b.attachments.some((a) => ["MP3", "M4B", "M4A", "OGG", "OPUS", "WAV", "FLAC", "AAC"].includes(a.format))) {
      formatDistribution.Audiobook++;
    } else if (b.attachments.some((a) => ["EPUB", "PDF", "TXT"].includes(a.format))) {
      formatDistribution.Ebook++;
    } else {
      formatDistribution.Physical++;
    }
  }

  const ratio = annualGoal > 0 ? completed.length / annualGoal : 0;
  const plantStage: PlantGrowthStage =
    ratio >= 0.75 ? "Blooming" : ratio >= 0.35 ? "Flourishing" : ratio >= 0.12 ? "Growing" : "Seedling";

  const topGenre =
    Object.entries(
      activeBooks.flatMap((b) => b.genres).reduce<Record<string, number>>((acc, g) => {
        acc[g] = (acc[g] || 0) + 1;
        return acc;
      }, {})
    ).sort((a, b) => b[1] - a[1])[0]?.[0] || "Eclectic";

  const readingPersonality =
    listeningSec > readingSec
      ? {
          title: "The Velvet-Eared Storylistener",
          subtitle: `Drawn to ${topGenre} soundscapes and late-night chapters`,
          basis: "Based on your balance of actual listening minutes vs visual reading sessions.",
        }
      : {
          title: "The Candlelit Margin Archivist",
          subtitle: `Keeper of ${topGenre} worlds and annotated quotations`,
          basis: "Based on your reading sessions, highlights, and bookshelf curation.",
        };

  return {
    booksCompleted: completed.length,
    pagesRead,
    actualReadingMinutes: Math.round(readingSec / 60),
    actualListeningMinutes: Math.round(listeningSec / 60),
    contentListeningMinutes: Math.round(contentListeningSec / 60),
    chaptersHeard,
    currentStreakDays: run,
    longestStreakDays: longest,
    activeDaysCount: sortedDays.length,
    averageReadingPagesPerHour: readingSec > 0 ? Math.round((pagesRead / readingSec) * 3600) : 0,
    formatDistribution,
    plantStage,
    readingPersonality,
  };
}

export interface ValuationBreakdown {
  booksWithKnownPrice: number;
  booksUnknownPrice: number;
  totalsByCurrency: Record<string, { purchaseTotal: number; replacementTotal: number }>;
}

export function computeBookshelfValuation(books: PersonalBook[]): ValuationBreakdown {
  // Deduplicate by book ID so shared membership across shelves never double-counts
  const seen = new Set<string>();
  let booksWithKnownPrice = 0;
  let booksUnknownPrice = 0;
  const totalsByCurrency: Record<string, { purchaseTotal: number; replacementTotal: number }> = {};

  for (const b of books) {
    if (b.readingStatus === "REMOVED" || seen.has(b.id)) continue;
    seen.add(b.id);
    if (typeof b.purchasePrice === "number" && b.purchasePrice > 0) {
      booksWithKnownPrice++;
      const cur = b.purchaseCurrency || "USD";
      if (!totalsByCurrency[cur]) totalsByCurrency[cur] = { purchaseTotal: 0, replacementTotal: 0 };
      totalsByCurrency[cur].purchaseTotal += b.purchasePrice;
      totalsByCurrency[cur].replacementTotal += b.estimatedReplacementValue || b.purchasePrice;
    } else {
      // Unknown is NOT treated as zero in averages/counts
      booksUnknownPrice++;
    }
  }
  return { booksWithKnownPrice, booksUnknownPrice, totalsByCurrency };
}

export function evaluateAchievements(
  existing: AchievementRecord[],
  books: PersonalBook[],
  sessions: ReadingSessionRecord[],
  streakDays: number
): AchievementRecord[] {
  const active = books.filter((b) => b.readingStatus !== "REMOVED");
  const completed = active.filter((b) => b.readingStatus === "COMPLETED");
  const totalPages = completed.reduce((s, b) => s + b.totalPages, 0) + sessions.reduce((s, x) => s + x.pagesDelta, 0);
  const listenHours = sessions.filter((s) => s.kind !== "reading").reduce((s, x) => s + x.actualDurationSeconds, 0) / 3600;
  const longestSessionMin = sessions.reduce((m, s) => Math.max(m, Math.round(s.actualDurationSeconds / 60)), 0);
  const genreCount = new Set(active.flatMap((b) => b.genres)).size;
  const rereadCompleted = completed.filter((b) => b.cycles.length > 1).length;
  const seriesCounts = new Map<string, number>();
  for (const b of active) if (b.series) seriesCounts.set(b.series, (seriesCounts.get(b.series) || 0) + 1);
  const maxSeries = Math.max(0, ...seriesCounts.values());

  const now = new Date().toISOString().slice(0, 10);
  return existing.map((a) => {
    let progress = a.progress;
    switch (a.id) {
      case "ach-first":
        progress = completed.length;
        break;
      case "ach-bookworm":
        progress = completed.length;
        break;
      case "ach-century":
        progress = completed.length;
        break;
      case "ach-listener":
        progress = Number(listenHours.toFixed(1));
        break;
      case "ach-turner":
        progress = totalPages;
        break;
      case "ach-series":
        progress = maxSeries;
        break;
      case "ach-marathon":
        progress = longestSessionMin;
        break;
      case "ach-streak":
        progress = streakDays;
        break;
      case "ach-explorer":
        progress = genreCount;
        break;
      case "ach-reread":
        progress = rereadCompleted;
        break;
    }
    const unlocked = a.unlocked || progress >= a.target;
    return {
      ...a,
      progress,
      unlocked,
      unlockedAt: unlocked ? a.unlockedAt || now : undefined,
    };
  });
}

export function forecastBookCompletion(book: PersonalBook, pagesPerDay = 32): string {
  if (book.readingStatus === "COMPLETED") return "Completed";
  const remaining = Math.max(0, book.totalPages - book.currentPage);
  if (remaining === 0) return "Ready to seal";
  const days = Math.max(1, Math.ceil(remaining / Math.max(5, pagesPerDay)));
  const eta = new Date(Date.now() + days * 86400000);
  return `${eta.toLocaleDateString(undefined, { month: "short", day: "numeric" })} (~${days}d at ${pagesPerDay} p/day)`;
}
