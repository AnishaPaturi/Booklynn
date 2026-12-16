export type ReadingFormat = "EPUB" | "PDF" | "TXT" | "PHYSICAL";
export type ReaderMode = "conventional" | "immersive";
export type PageLayoutMode = "auto" | "single" | "double" | "scroll";
export type RenderQuality = "low" | "balanced" | "high";

export type ReadingLocationAnchor = {
  format: ReadingFormat;
  bookId: string;
  bookFileId?: string;
  chapterIndex: number;
  chapterHref?: string;
  chapterTitle?: string;
  cfi?: string;
  pageNumber?: number;
  totalPages?: number;
  charOffset?: number;
  progressPercentage: number;
  snippet?: string;
  updatedAt?: string;
};

export type PaperThemeId =
  | "clean_white"
  | "warm_parchment"
  | "vintage_sepia"
  | "evening_library"
  | "amoled_black"
  | "soft_sage"
  | "custom";

export type EnvironmentPresetId =
  | "vintage_library"
  | "midnight_study"
  | "botanical_retreat"
  | "fantasy_library"
  | "minimal_room"
  | "custom";

export type AmbientSoundId =
  | "silence"
  | "rain"
  | "fireplace"
  | "forest"
  | "wind"
  | "cafe";

export type DeskObject = {
  id: string;
  kind: "plant" | "candle" | "ornament" | "lamp" | "companion" | "figurine";
  label: string;
  x: number; // -1.8 .. 1.8
  z: number; // -0.9 .. 0.9
  scale: number; // 0.5 .. 1.6
  rotation: number; // -180 .. 180
  color?: string;
};

export type ReaderPreferences = {
  fontFamily:
    | "Newsreader"
    | "EB Garamond"
    | "Lora"
    | "Literata"
    | "Inter"
    | "OpenDyslexic";
  fontSize: number; // 14 .. 30
  fontWeight: "400" | "500" | "600";
  lineSpacing: number; // 1.2 .. 2.1
  letterSpacing: number; // -0.5 .. 2.5
  paragraphSpacing: number; // 6 .. 28
  pageMargins: number; // 12 .. 48
  textAlign: "left" | "justify";
  paragraphIndent: boolean;
  publisherStyles: boolean;
  readingDirection: "auto" | "ltr" | "rtl";
  layoutMode: PageLayoutMode;
  paperTheme: PaperThemeId;
  paperTextureIntensity: number; // 0 .. 100
  customBgColor: string;
  customTextColor: string;
  preferredMode: ReaderMode;
  skipOpeningAnimation: boolean;
  pageTurnSound: boolean;
  hapticFeedback: boolean;
  renderQuality: RenderQuality;
  distractionFreeEnv: boolean;
  environmentPreset: EnvironmentPresetId;
  deskMaterial: "walnut" | "mahogany" | "oak" | "linen" | "stone";
  deskColor: string;
  lampStyle: "brass_banker" | "candle_sconce" | "modern_arch" | "none";
  lightIntensity: number; // 0 .. 100
  lightTemperature: number; // 2400 .. 6500
  ambientIntensity: number; // 0 .. 100
  shadowsEnabled: boolean;
  cameraAngle: number; // -25 .. 25 degrees
  bookOffsetX: number; // -0.4 .. 0.4
  bookTilt: number; // -12 .. 24 degrees
  deskObjects: DeskObject[];
  usePhaseCFigurine: boolean;
  ambientSound: AmbientSoundId;
  ambientVolume: number; // 0 .. 100
  ambientDuckOnNarration: boolean;
  highlightLabels: Record<HighlightColorKey, string>;
  activePresetName: string;
  aiConsentGranted: boolean;
};

export type HighlightColorKey =
  | "YELLOW"
  | "ROSE"
  | "SAGE"
  | "BLUE"
  | "LAVENDER"
  | "PEACH";

export type BookmarkEntry = {
  id: string;
  book_id: string;
  book_file_id?: string | null;
  label?: string | null;
  note?: string | null;
  location_type: string;
  location_value: string;
  page_number?: number | null;
  chapter_title?: string | null;
  chapter_index?: number | null;
  created_at: string;
  updated_at: string;
};

export type HighlightEntry = {
  id: string;
  book_id: string;
  book_file_id?: string | null;
  selected_text: string;
  location_type: string;
  start_location: string;
  end_location: string;
  page_number?: number | null;
  color: string;
  annotation_note?: string | null;
  chapter_title?: string | null;
  chapter_index?: number | null;
  custom_label?: string | null;
  is_favorite_quote?: boolean;
  created_at: string;
  updated_at: string;
};

export type AnnotationEntry = {
  id: string;
  book_id: string;
  book_file_id?: string | null;
  type: string;
  selected_text?: string | null;
  note_text?: string | null;
  color?: string | null;
  page_number?: number | null;
  location_data?: string;
  chapter_title?: string | null;
  chapter_index?: number | null;
  tags_json?: string;
  created_at: string;
  updated_at: string;
};

export type VoiceNoteEntry = {
  id: string;
  book_id: string;
  book_file_id?: string | null;
  title: string;
  chapter_title?: string | null;
  location_type?: string | null;
  location_value?: string | null;
  page_number?: number | null;
  duration_ms: number;
  mime_type: string;
  byte_size: number;
  transcript?: string | null;
  transcript_status?: string;
  created_at: string;
  updated_at: string;
};

export type BookNoteEntry = {
  id: string;
  book_id: string;
  title: string;
  content: string;
  note_category: string;
  chapter_title?: string | null;
  chapter_index?: number | null;
  tags_json?: string;
  is_ai_generated?: boolean;
  created_at: string;
  updated_at: string;
};

export type ReviewDecorationMotif =
  | "pressed_flower"
  | "botanical_sprig"
  | "heart"
  | "flask"
  | "atom"
  | "dragon"
  | "celestial_stars"
  | "crescent_moon"
  | "mountains"
  | "antique_letter"
  | "wax_seal"
  | "ribbon"
  | "gothic_flourish"
  | "handwritten_arrow"
  | "brush_stroke"
  | "fantasy_sword";

export type ReviewDecoration = {
  id: string;
  motif: ReviewDecorationMotif;
  x: number; // percentage 0..100
  y: number; // percentage 0..100
  scale: number; // 0.5..2.0
  rotation: number; // -180..180
  opacity: number; // 0.2..1.0
  color: string;
};

export type ReviewSectionId =
  | "storyOverview"
  | "whatILoved"
  | "myReview"
  | "favouriteMoments"
  | "characterReflections"
  | "whoShouldRead"
  | "finalThought";

export type IllustratedReviewDocument = {
  titleHeading: string;
  bookTitle: string;
  authorName: string;
  genre: string;
  setting: string;
  pageCount: string;
  publicationDate: string;
  startedAt: string;
  completedAt: string;
  readingDuration: string;
  ratingStars: number | null;
  recommendationVerdict: string;
  featuredQuote: {
    text: string;
    sourceLocation: string;
    sourceEntryId?: string;
  } | null;
  sections: Record<
    ReviewSectionId,
    {
      heading: string;
      body: string;
      visible: boolean;
    }
  >;
  sectionOrder: ReviewSectionId[];
  insufficientDataNotice?: string;
};

export type IllustratedReviewDesign = {
  themeName: string;
  template: "two_column_editorial" | "classic_scrapbook" | "minimal_archival";
  paperTexture:
    | "aged_parchment"
    | "notebook_ruled"
    | "linen_cream"
    | "midnight_vellum";
  palette: {
    bg: string;
    paper: string;
    ink: string;
    body: string;
    meta: string;
    accent: string;
    secondary: string;
    brushStroke: string;
    quoteBg: string;
  };
  typography: {
    headingFont: string;
    bodyFont: string;
    quoteFont: string;
    headingScale: number;
    bodySize: number;
  };
  coverPresentation: "3d_angled" | "flat_framed" | "ribbon_pinned";
  coverScale: number;
  ratingPlacement: "beside_cover" | "below_cover" | "header";
  decorations: ReviewDecoration[];
};

export type IllustratedReviewRecord = {
  id: string;
  book_id: string;
  book_title?: string;
  reading_cycle_id?: string | null;
  source_scope: "CURRENT_SESSION" | "ALL_HISTORY" | "SELECTED_SESSIONS";
  title_heading: string;
  rating_stars?: number | null;
  recommendation_verdict?: string | null;
  document_json: string;
  design_json: string;
  source_entry_ids?: string;
  ai_provenance?: string;
  generation_status: string;
  privacy_settings?: string;
  version: number;
  created_at: string;
  updated_at: string;
};

export type ReadingSessionRecord = {
  id: string;
  book_id: string;
  book_title?: string;
  book_file_id?: string | null;
  reading_format: ReadingFormat;
  started_at: string;
  ended_at?: string | null;
  active_seconds: number;
  paused_seconds: number;
  start_location?: string | null;
  end_location?: string | null;
  start_chapter?: string | null;
  end_chapter?: string | null;
  start_progress: number;
  end_progress: number;
  pages_read: number;
  chapters_completed: number;
  session_status: "ACTIVE" | "PAUSED" | "COMPLETED" | "CORRECTED";
  is_manual: boolean;
  note?: string | null;
};

export type EbookChapter = {
  index: number;
  id: string;
  title: string;
  href: string;
  htmlContent: string;
  plainText: string;
  wordCount: number;
  rtl: boolean;
};

export type EbookTocItem = {
  title: string;
  href: string;
  chapterIndex: number;
  pageNumber: number;
  level: number;
};

export type EbookManifest = {
  bookId: string;
  fileId: string;
  format: "EPUB" | "PDF" | "TXT";
  title: string;
  author: string;
  language: string;
  rtl: boolean;
  fixedLayout: boolean;
  drmProtected: boolean;
  passwordRequired: boolean;
  hasTextLayer: boolean;
  totalChapters: number;
  totalPages: number;
  totalWords: number;
  toc: EbookTocItem[];
  chapters: EbookChapter[];
  notice?: string | null;
};

/**
 * Phase E Audiobook & Narration Compatibility Contract.
 * Phase E can plug its alignment & playback engine into these stable hooks
 * without replacing the Phase D reader, bookmark, or ambient audio systems.
 */
export interface PhaseENarrationBridge {
  getCurrentAnchor(): ReadingLocationAnchor | null;
  jumpToAnchor(anchor: ReadingLocationAnchor): Promise<void>;
  getChapterPlainText(chapterIndex: number): string;
  highlightNarrationSpan(
    chapterIndex: number,
    charStart: number,
    charEnd: number,
  ): void;
  clearNarrationHighlight(): void;
  onNarrationStateChange(isNarrating: boolean): void; // Ducks/pauses ambient audio cleanly
  attachTimestampVoiceNote?(
    audioPositionMs: number,
    anchor: ReadingLocationAnchor,
  ): void;
}
