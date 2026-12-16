import type { Book } from "../library/model";
import { duration } from "../library/model";
import type {
  AnnotationEntry,
  BookNoteEntry,
  HighlightEntry,
  IllustratedReviewDesign,
  IllustratedReviewDocument,
  ReadingSessionRecord,
  ReviewDecoration,
  ReviewSectionId,
} from "./types";

const DEFAULT_SECTION_ORDER: ReviewSectionId[] = [
  "storyOverview",
  "whatILoved",
  "myReview",
  "favouriteMoments",
  "characterReflections",
  "whoShouldRead",
  "finalThought",
];

function containsAny(haystack: string, needles: string[]): boolean {
  const lower = haystack.toLowerCase();
  return needles.some((n) => lower.includes(n));
}

/**
 * Adaptive book-specific visual design engine.
 * Synthesizes distinct, editorial scrapbook identities for arbitrary books
 * based on genre, subgenre, tags, mood, title/synopsis cues, and cover hues.
 */
export function synthesizeBookReviewDesign(
  book: Book,
  hints: {
    highlights?: HighlightEntry[];
    notes?: BookNoteEntry[];
    dominantCoverColor?: string;
  } = {},
): IllustratedReviewDesign {
  const textPool = [
    book.title,
    book.author,
    book.details.genre || "",
    book.details.tags || "",
    book.description || "",
    ...(hints.notes || []).map((n) => n.content),
  ].join(" ");

  const isScienceRomance =
    containsAny(textPool, ["hypothesis", "scientist", "phd", "lab", "biology", "chemistry", "stanford"]) ||
    (containsAny(textPool, ["romance", "love"]) && containsAny(textPool, ["stem", "academic", "professor", "research"]));

  const isDragonWarFantasy = containsAny(textPool, [
    "dragon",
    "fourth wing",
    "rider",
    "wyvern",
    "war college",
    "basgiath",
    "sword",
    "battle",
  ]);

  const isCelestialFantasy = containsAny(textPool, [
    "mist and fury",
    "velaris",
    "fae",
    "night court",
    "starlight",
    "celestial",
    "constellation",
    "astral",
    "moon",
  ]);

  const isDarkDramatic = containsAny(textPool, [
    "god of fury",
    "dark romance",
    "mafia",
    "gothic",
    "revenge",
    "obsidian",
    "thriller",
    "murder",
    "noir",
  ]);

  const isBotanicalNature = containsAny(textPool, [
    "botanical",
    "garden",
    "forest",
    "herb",
    "cottage",
    "wild",
    "nature",
    "flowers",
  ]);

  if (isScienceRomance) {
    return {
      themeName: "Romantic Academic Notebook",
      template: "two_column_editorial",
      paperTexture: "notebook_ruled",
      palette: {
        bg: "#F6EFF0",
        paper: "#FCF9F6",
        ink: "#1E2D44",
        body: "#343238",
        meta: "#756871",
        accent: "#3B6C9E",
        secondary: "#D98A9C",
        brushStroke: "#9BBCE0",
        quoteBg: "#F3E5E9",
      },
      typography: {
        headingFont: "ReaderNewsreader",
        bodyFont: "Body",
        quoteFont: "Italic",
        headingScale: 1,
        bodySize: 13,
      },
      coverPresentation: "3d_angled",
      coverScale: 1,
      ratingPlacement: "below_cover",
      decorations: [
        { id: "d1", motif: "brush_stroke", x: 18, y: 6, scale: 1.35, rotation: -2, opacity: 0.75, color: "#9BBCE0" },
        { id: "d2", motif: "flask", x: 88, y: 12, scale: 1, rotation: 8, opacity: 0.85, color: "#3B6C9E" },
        { id: "d3", motif: "heart", x: 5, y: 34, scale: 0.85, rotation: -12, opacity: 0.85, color: "#D98A9C" },
        { id: "d4", motif: "atom", x: 14, y: 84, scale: 0.95, rotation: 14, opacity: 0.72, color: "#3B6C9E" },
        { id: "d5", motif: "handwritten_arrow", x: 52, y: 31, scale: 0.85, rotation: 6, opacity: 0.75, color: "#D98A9C" },
        { id: "d6", motif: "heart", x: 84, y: 90, scale: 0.85, rotation: 10, opacity: 0.8, color: "#D98A9C" },
      ],
    };
  }

  if (isDragonWarFantasy) {
    return {
      themeName: "Ember & Parchment Codex",
      template: "two_column_editorial",
      paperTexture: "aged_parchment",
      palette: {
        bg: "#EFE3C8",
        paper: "#F7EEDB",
        ink: "#231B15",
        body: "#382B22",
        meta: "#725B47",
        accent: "#B88E38",
        secondary: "#6B2D25",
        brushStroke: "#D9BA73",
        quoteBg: "#EADAC0",
      },
      typography: {
        headingFont: "ReaderGaramond",
        bodyFont: "ReaderLora",
        quoteFont: "Italic",
        headingScale: 1.04,
        bodySize: 13,
      },
      coverPresentation: "3d_angled",
      coverScale: 1.04,
      ratingPlacement: "beside_cover",
      decorations: [
        { id: "d1", motif: "dragon", x: 86, y: 10, scale: 1.2, rotation: -6, opacity: 0.88, color: "#2D221B" },
        { id: "d2", motif: "fantasy_sword", x: 9, y: 20, scale: 1.0, rotation: 18, opacity: 0.8, color: "#B88E38" },
        { id: "d3", motif: "wax_seal", x: 87, y: 88, scale: 1.05, rotation: -8, opacity: 0.92, color: "#7A2E24" },
        { id: "d4", motif: "gothic_flourish", x: 50, y: 94, scale: 1.1, rotation: 0, opacity: 0.72, color: "#B88E38" },
      ],
    };
  }

  if (isCelestialFantasy) {
    return {
      themeName: "Starlight Night Court",
      template: "classic_scrapbook",
      paperTexture: "midnight_vellum",
      palette: {
        bg: "#161B2E",
        paper: "#1F2640",
        ink: "#F2EFEA",
        body: "#D5D9E8",
        meta: "#9CA7C9",
        accent: "#9F84D6",
        secondary: "#C6D2E6",
        brushStroke: "#3C4672",
        quoteBg: "#283052",
      },
      typography: {
        headingFont: "ReaderNewsreader",
        bodyFont: "ReaderLiterata",
        quoteFont: "Italic",
        headingScale: 1.02,
        bodySize: 13,
      },
      coverPresentation: "3d_angled",
      coverScale: 1.02,
      ratingPlacement: "below_cover",
      decorations: [
        { id: "d1", motif: "crescent_moon", x: 87, y: 10, scale: 1.15, rotation: -10, opacity: 0.9, color: "#D9E1F2" },
        { id: "d2", motif: "celestial_stars", x: 12, y: 12, scale: 1.1, rotation: 0, opacity: 0.88, color: "#9F84D6" },
        { id: "d3", motif: "mountains", x: 50, y: 92, scale: 1.3, rotation: 0, opacity: 0.55, color: "#7A89B8" },
        { id: "d4", motif: "celestial_stars", x: 88, y: 58, scale: 0.9, rotation: 15, opacity: 0.85, color: "#D9E1F2" },
      ],
    };
  }

  if (isDarkDramatic) {
    return {
      themeName: "Oxblood & Charcoal Editorial",
      template: "two_column_editorial",
      paperTexture: "aged_parchment",
      palette: {
        bg: "#23191A",
        paper: "#2F2123",
        ink: "#F6ECE8",
        body: "#DED0CC",
        meta: "#AC9490",
        accent: "#A84438",
        secondary: "#C29B47",
        brushStroke: "#5E2326",
        quoteBg: "#3C282B",
      },
      typography: {
        headingFont: "ReaderGaramond",
        bodyFont: "Body",
        quoteFont: "Italic",
        headingScale: 1.05,
        bodySize: 13,
      },
      coverPresentation: "flat_framed",
      coverScale: 1,
      ratingPlacement: "beside_cover",
      decorations: [
        { id: "d1", motif: "gothic_flourish", x: 87, y: 11, scale: 1.1, rotation: 0, opacity: 0.82, color: "#C29B47" },
        { id: "d2", motif: "wax_seal", x: 88, y: 88, scale: 1.0, rotation: 6, opacity: 0.9, color: "#A84438" },
        { id: "d3", motif: "heart", x: 10, y: 84, scale: 0.95, rotation: -10, opacity: 0.78, color: "#A84438" },
      ],
    };
  }

  if (isBotanicalNature) {
    return {
      themeName: "Pressed Herbarium",
      template: "classic_scrapbook",
      paperTexture: "linen_cream",
      palette: {
        bg: "#EAEFE6",
        paper: "#F8FAF5",
        ink: "#1E2B22",
        body: "#344438",
        meta: "#687B6C",
        accent: "#384F3E",
        secondary: "#9C7A4C",
        brushStroke: "#BDD0BE",
        quoteBg: "#E3ECE3",
      },
      typography: {
        headingFont: "ReaderLora",
        bodyFont: "ReaderLiterata",
        quoteFont: "Italic",
        headingScale: 1,
        bodySize: 13,
      },
      coverPresentation: "ribbon_pinned",
      coverScale: 1,
      ratingPlacement: "below_cover",
      decorations: [
        { id: "d1", motif: "pressed_flower", x: 88, y: 11, scale: 1.15, rotation: 12, opacity: 0.85, color: "#5E8B66" },
        { id: "d2", motif: "botanical_sprig", x: 10, y: 86, scale: 1.15, rotation: -18, opacity: 0.82, color: "#384F3E" },
        { id: "d3", motif: "ribbon", x: 50, y: 6, scale: 1.1, rotation: 0, opacity: 0.78, color: "#9C7A4C" },
      ],
    };
  }

  // Warm Literary Archive (adapts accent from cover color or genre)
  const accent = hints.dominantCoverColor || "#6B2D25";
  const brush = "#D8CBB7";
  const isSciFi = containsAny(textPool, ["sci-fi", "science fiction", "space", "galaxy", "cyber"]);
  const isMystery = containsAny(textPool, ["mystery", "detective", "clue", "crime"]);

  const decorations: ReviewDecoration[] = isSciFi
    ? [
        { id: "d1", motif: "celestial_stars", x: 88, y: 12, scale: 1.05, rotation: 0, opacity: 0.85, color: accent },
        { id: "d2", motif: "atom", x: 10, y: 86, scale: 1, rotation: 12, opacity: 0.8, color: "#3B6C9E" },
        { id: "d3", motif: "wax_seal", x: 87, y: 89, scale: 0.95, rotation: 0, opacity: 0.9, color: "#7A2E24" },
      ]
    : isMystery
      ? [
          { id: "d1", motif: "antique_letter", x: 87, y: 12, scale: 1.05, rotation: -8, opacity: 0.85, color: "#7A4E2E" },
          { id: "d2", motif: "handwritten_arrow", x: 12, y: 42, scale: 0.9, rotation: 8, opacity: 0.78, color: accent },
          { id: "d3", motif: "wax_seal", x: 87, y: 88, scale: 0.95, rotation: 0, opacity: 0.9, color: "#7A2E24" },
        ]
      : [
          { id: "d1", motif: "brush_stroke", x: 22, y: 6, scale: 1.25, rotation: -1, opacity: 0.72, color: "#D6B781" },
          { id: "d2", motif: "pressed_flower", x: 88, y: 12, scale: 1.05, rotation: 14, opacity: 0.82, color: "#6B2D25" },
          { id: "d3", motif: "antique_letter", x: 10, y: 88, scale: 1, rotation: -10, opacity: 0.78, color: "#7A4E2E" },
          { id: "d4", motif: "wax_seal", x: 88, y: 89, scale: 0.95, rotation: 0, opacity: 0.9, color: "#7A2E24" },
        ];

  return {
    themeName: isSciFi ? "Astral Archive" : isMystery ? "Dossier & Ink" : "Vintage Literary Scrapbook",
    template: "two_column_editorial",
    paperTexture: "aged_parchment",
    palette: {
      bg: "#F4EFE6",
      paper: "#FBF8F3",
      ink: "#241812",
      body: "#3A2A22",
      meta: "#7A685A",
      accent,
      secondary: "#C29B47",
      brushStroke: brush,
      quoteBg: "#EFE6D5",
    },
    typography: {
      headingFont: "ReaderNewsreader",
      bodyFont: "ReaderLora",
      quoteFont: "Italic",
      headingScale: 1,
      bodySize: 13,
    },
    coverPresentation: "3d_angled",
    coverScale: 1,
    ratingPlacement: "beside_cover",
    decorations,
  };
}

/**
 * Grounds a structured review page strictly in real user Journal entries & verified book metadata.
 * Never fabricates quotations, star ratings, recommendation verdicts, or personal feelings.
 */
export function composeGroundedReviewDocument(params: {
  book: Book;
  highlights: HighlightEntry[];
  annotations: AnnotationEntry[];
  notes: BookNoteEntry[];
  sessions: ReadingSessionRecord[];
  scopeLabel: string;
}): {
  document: IllustratedReviewDocument;
  sourceEntryIds: string[];
  hasSufficientPersonalData: boolean;
} {
  const { book, highlights, annotations, notes, sessions } = params;
  const sourceIds: string[] = [];

  const favQuote =
    highlights.find((h) => h.is_favorite_quote) || highlights[0] || null;
  if (favQuote) sourceIds.push(favQuote.id);

  const charNotes = notes.filter((n) => n.note_category === "CHARACTER_OBSERVATION");
  const reactionNotes = notes.filter((n) =>
    ["READING_REACTION", "REFLECTION", "THEORY", "CHAPTER_SUMMARY"].includes(
      n.note_category,
    ),
  );
  const annotatedHighlights = highlights.filter((h) => !!h.annotation_note);

  highlights.slice(0, 12).forEach((h) => sourceIds.push(h.id));
  notes.slice(0, 12).forEach((n) => sourceIds.push(n.id));
  annotations.slice(0, 12).forEach((a) => sourceIds.push(a.id));

  const totalSec = sessions
    .filter((s) => s.book_id === book.id)
    .reduce((sum, s) => sum + (s.active_seconds || 0), 0);

  const hasPersonal =
    highlights.length > 0 ||
    annotations.length > 0 ||
    notes.length > 0 ||
    !!book.review?.trim();

  const momentsLines: string[] = [];
  for (const h of highlights.slice(0, 3)) {
    const loc = h.chapter_title
      ? h.chapter_title
      : h.page_number
        ? `Page ${h.page_number}`
        : "Saved passage";
    momentsLines.push(`• “${h.selected_text.slice(0, 140)}” (${loc})`);
  }
  for (const ah of annotatedHighlights.slice(0, 2)) {
    momentsLines.push(`• Note: ${ah.annotation_note}`);
  }

  const lovedLines: string[] = [];
  for (const n of reactionNotes.slice(0, 2)) {
    lovedLines.push(`${n.title}: ${n.content.slice(0, 180)}`);
  }
  for (const a of annotations.slice(0, 2)) {
    if (a.note_text) lovedLines.push(a.note_text.slice(0, 160));
  }

  const charLines = charNotes.map((n) => `${n.title}: ${n.content.slice(0, 180)}`);

  const doc: IllustratedReviewDocument = {
    titleHeading: "BOOK REVIEW",
    bookTitle: book.title,
    authorName: book.author || "Unknown Author",
    genre: book.details.genre || "",
    setting: "",
    pageCount: book.totalPages ? `${book.totalPages} pages` : "",
    publicationDate: book.publicationDate || "",
    startedAt: book.startedAt || "",
    completedAt: book.completedAt || "",
    readingDuration: totalSec >= 60 ? duration(totalSec) : "",
    ratingStars: book.stars != null ? book.stars : null,
    recommendationVerdict: "",
    featuredQuote: favQuote
      ? {
          text: favQuote.selected_text.slice(0, 240),
          sourceLocation:
            favQuote.chapter_title ||
            (favQuote.page_number ? `Page ${favQuote.page_number}` : "Saved Highlight"),
          sourceEntryId: favQuote.id,
        }
      : null,
    sections: {
      storyOverview: {
        heading: "Story Overview",
        body: book.description
          ? book.description.slice(0, 380)
          : "Add a brief factual overview of the story (no publisher synopsis attached yet).",
        visible: !!book.description,
      },
      whatILoved: {
        heading: "What Stood Out",
        body: lovedLines.length
          ? lovedLines.join("\n\n")
          : "No personal reading reactions recorded yet. Add your thoughts in the editor or your Journal.",
        visible: lovedLines.length > 0,
      },
      myReview: {
        heading: "My Review",
        body: book.review?.trim()
          ? book.review.trim()
          : notes[0]?.content
            ? notes[0].content.slice(0, 360)
            : "Personal review awaiting your words.",
        visible: !!(book.review?.trim() || notes.length),
      },
      favouriteMoments: {
        heading: "Saved Moments & Passages",
        body: momentsLines.length
          ? momentsLines.join("\n")
          : "Highlight passages while reading to populate your saved moments.",
        visible: momentsLines.length > 0,
      },
      characterReflections: {
        heading: "Character Reflections",
        body: charLines.length
          ? charLines.join("\n\n")
          : "No character observations recorded yet.",
        visible: charLines.length > 0,
      },
      whoShouldRead: {
        heading: "Who Should Read This?",
        body: "",
        visible: false,
      },
      finalThought: {
        heading: "Final Thought",
        body: book.review?.trim()
          ? ""
          : reactionNotes[reactionNotes.length - 1]?.content?.slice(0, 180) || "",
        visible: false,
      },
    },
    sectionOrder: DEFAULT_SECTION_ORDER,
    insufficientDataNotice: hasPersonal
      ? undefined
      : "Sparse Journal data: add your personal rating, highlights, or review in the editor. No opinions or quotations were fabricated.",
  };

  return {
    document: doc,
    sourceEntryIds: [...new Set(sourceIds)],
    hasSufficientPersonalData: hasPersonal,
  };
}
