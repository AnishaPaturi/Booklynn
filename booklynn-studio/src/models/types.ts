export type RecordOrigin = "sample" | "user";

export type ReadingStatus = "TBR" | "CURRENTLY_READING" | "CURRENTLY_LISTENING" | "COMPLETED" | "DNF" | "REMOVED";

export type TbrPriority = "NEXT_UP" | "HIGH" | "NORMAL" | "SOMEDAY";

export type SyncState =
  | "Synced"
  | "Saving…"
  | "Saved on this device"
  | "Waiting for connection"
  | "Changes pending"
  | "Sync failed"
  | "Review conflict";

export type GraphicsQuality = "Automatic" | "Low" | "Balanced" | "High" | "Ultra";

export type SanctuaryEnvironmentId =
  | "Vintage Library"
  | "Classic Study"
  | "Botanical Retreat"
  | "Minimal Reading Room"
  | "Midnight Study"
  | "Fantasy Sanctuary";

export type SeasonId = "Spring" | "Summer" | "Autumn" | "Winter";
export type CompanionId = "Cat" | "Dog" | "Rabbit" | "No Companion";
export type WallMaterialId = "Parchment" | "Cream Linen" | "Muted Forest" | "Muted Oxblood" | "Natural Stone";
export type ShelfMaterialId = "Walnut" | "Mahogany" | "Honey Oak" | "Espresso" | "Aged Ivory" | "Cherry";
export type ShelfStyleId =
  | "Floating"
  | "Classic Freestanding"
  | "Tall Library"
  | "Cubby"
  | "Arched"
  | "Glass Cabinet"
  | "Open Minimalist"
  | "Mantel";

export type LightTemperatureId = "Warm" | "Neutral" | "Cool" | "Off";
export type ReadingPlantType = "Fern" | "Olive" | "Ivy" | "Bonsai" | "None";
export type PlantGrowthStage = "Seedling" | "Growing" | "Flourishing" | "Blooming";

// Domain 1: Authentication
export interface UserAccount {
  id: string;
  email: string;
  displayName: string;
  username?: string;
  bio: string;
  avatarId: string;
  avatarFrame: "Antique Brass" | "Botanical" | "Celestial" | "Royal Oxblood" | "Achievement";
  avatarTitle: string;
  memberSince: string;
  onboardingComplete: boolean;
  onboardingStep: number;
  discoveryEnabled: boolean;
  referralCode?: string;
  recordOrigin: RecordOrigin;
}

export interface DeviceSession {
  id: string;
  deviceName: string;
  platform: "PWA Web" | "Android" | "iOS" | "Desktop";
  lastActiveAt: string;
  current: boolean;
}

// Domain 2 & 3: Catalogue, Editions & Visual Assets
export type R02SourceTier =
  | "edition_authentic"
  | "user_spine_photo"
  | "internet_crop"
  | "designed_fallback";

export interface VisualAssetRecord {
  id: string;
  ownerId: string;
  contentHash: string;
  kind: "cover" | "spine" | "back" | "avatar" | "illustration" | "glb_model";
  sourceTier: R02SourceTier;
  authentic: boolean;
  dataUrl?: string;
  primaryColor: string;
  accentColor: string;
  textColor: string;
  widthPx?: number;
  heightPx?: number;
  provenanceNote: string;
  createdAt: string;
}

export interface BookFormatAttachment {
  id: string;
  format: "EPUB" | "PDF" | "TXT" | "MP3" | "M4B" | "M4A" | "AAC" | "WAV" | "FLAC" | "OGG" | "OPUS" | "PHYSICAL";
  fileName: string;
  fileSizeBytes: number;
  sha256: string;
  storagePolicy: "local_only" | "booklynn_managed" | "metadata_only";
  durationSeconds?: number;
  pageCount?: number;
  chapters?: EpubChapter[];
  audioTracks?: AudiobookTrack[];
  addedAt: string;
}

export interface EpubChapter {
  index: number;
  id: string;
  title: string;
  href: string;
  text: string;
  wordCount: number;
  startCharOffset: number;
}

export interface AudiobookTrack {
  index: number;
  title: string;
  fileName: string;
  durationSeconds: number;
  startOffsetSeconds: number;
  confidence: number;
  objectUrl?: string;
  recognizedBy: "embedded_metadata" | "ordered_files" | "ebook_structure" | "speech_recognition" | "manual";
}

// Domain 4: Personal Library
export interface PersonalBook {
  id: string;
  workId: string;
  editionId: string;
  ownerId: string;
  recordOrigin: RecordOrigin;
  title: string;
  author: string;
  series?: string;
  seriesNumber?: number;
  isbn?: string;
  publisher?: string;
  publicationDate?: string;
  edition?: string;
  language: string;
  genres: string[];
  tags: string[];
  synopsis: string;
  totalPages: number;
  currentPage: number;
  progressPercent: number;
  readingStatus: ReadingStatus;
  tbrPriority: TbrPriority;
  favorite: boolean;
  rating: number; // 0 .. 5 in 0.5 steps
  personalReview: string;
  dnfReason?: string;
  dnfLocation?: string;
  startedAt?: string;
  completedAt?: string;
  dnfAt?: string;
  createdAt: string;
  updatedAt: string;
  removedAt?: string; // 30-day recovery window
  revision: number;
  heightMm: number;
  thicknessMm: number;
  bindingType: "hardcover" | "paperback";
  spineColor: string;
  coverColor: string;
  spineHue: number;
  spineSaturation: number;
  spineLightness: number;
  spineTier: R02SourceTier;
  coverAssetId?: string;
  spineAssetId?: string;
  backAssetId?: string;
  purchasePrice?: number;
  purchaseCurrency?: string;
  purchaseDate?: string;
  estimatedReplacementValue?: number;
  valuationSource?: string;
  attachments: BookFormatAttachment[];
  currentCycleId: string;
  cycles: ReadingCycle[];
  audioDurationSeconds: number;
  audioPositionSeconds: number;
  currentChapterIndex: number;
  sampleQuote?: string;
}

export interface ReadingCycle {
  id: string;
  cycleNumber: number;
  startedAt: string;
  completedAt?: string;
  dnfAt?: string;
  rating?: number;
  format: "Ebook" | "Audiobook" | "Physical" | "Read-Along";
  reviewId?: string;
}

// Domain 5: Bookshelves & Collections + 3D Scene
export type BookOrientation = "upright" | "stacked" | "leaning_left" | "leaning_right" | "front_facing" | "pulled_forward";

export interface ShelfBookPlacement {
  bookId: string;
  level: number;
  slotIndex: number;
  xOffset: number;
  orientation: BookOrientation;
  pinned?: boolean;
  stackGroup?: number;
}

export interface SmartShelfRule {
  field: "genre" | "author" | "series" | "status" | "year" | "format" | "language" | "tag" | "rating";
  operator: "contains" | "equals" | "gte";
  value: string;
}

export interface BookshelfRecord {
  id: string;
  ownerId: string;
  recordOrigin: RecordOrigin;
  name: string;
  isSystemCollection: boolean;
  systemKind?: "CURRENTLY_READING" | "TBR" | "COMPLETED" | "DNF" | "FAVOURITES";
  hidden: boolean;
  orderIndex: number;
  style: ShelfStyleId;
  material: ShelfMaterialId;
  widthUnits: number;
  heightUnits: number;
  depthUnits: number;
  levels: number;
  boardThickness: number;
  hasBackPanel: boolean;
  integratedLight: boolean;
  glassDoorsOpen: boolean;
  nameplateStyle: "brass" | "engraved_wood";
  isSmart: boolean;
  smartCombinator: "AND" | "OR";
  smartRules: SmartShelfRule[];
  placements: ShelfBookPlacement[];
  originalPlacements: ShelfBookPlacement[];
  decorations: DecorationPlacement[];
  figurines: FigurineConfig[];
  revision: number;
  updatedAt: string;
}

export interface DecorationPlacement {
  id: string;
  assetKind:
    | "plant_ivy"
    | "plant_fern"
    | "plant_succulent"
    | "plant_bonsai"
    | "candle"
    | "lantern"
    | "bookends"
    | "photo_frame"
    | "ornament_globe"
    | "ornament_hourglass"
    | "ornament_clock"
    | "fairy_lights"
    | "trophy"
    | "ladder";
  label: string;
  level: number;
  x: number;
  y: number;
  z: number;
  rotationY: number;
  scale: number;
  color?: string;
}

export type FigurineStyle =
  | "Realistic painted collectible"
  | "Chibi"
  | "Bronze"
  | "Marble"
  | "Ceramic"
  | "Action figure"
  | "Fantasy sculpture";

export type FigurinePose =
  | "Standing"
  | "Sitting"
  | "Shelf-edge sitting (both legs)"
  | "Shelf-edge sitting (one leg)"
  | "Cross-legged"
  | "One knee raised"
  | "Leaning"
  | "Reclining"
  | "Kneeling"
  | "Reading"
  | "Holding accessory"
  | "Creature perching"
  | "Creature sleeping";

export interface FigurineConfig {
  id: string;
  name: string;
  bookTitle?: string;
  series?: string;
  style: FigurineStyle;
  pose: FigurinePose;
  hairColor: string;
  hairStyle: "short" | "long" | "braided" | "wavy" | "hooded";
  skinTone: string;
  clothingColor: string;
  cloakColor: string;
  accessory: "none" | "book" | "lantern" | "sword" | "flower" | "quill";
  accessoryHand: "left" | "right";
  expression: "serene" | "determined" | "smiling" | "mysterious";
  level: number;
  x: number;
  rotationY: number;
  scale: number;
  leftArmAngle: number;
  rightArmAngle: number;
  leftLegAngle: number;
  rightLegAngle: number;
  provenance: "starter" | "character_studio" | "glb_import" | "ai_edited";
  version: number;
}

// Domain 6, 7, 8: Progress, Sessions, History & Analytics
export interface ReadingSessionRecord {
  id: string;
  bookId: string;
  cycleId: string;
  kind: "reading" | "listening" | "read_along";
  mode: "conventional" | "immersive" | "audiobook" | "ai_narration";
  startedAt: string;
  endedAt: string;
  actualDurationSeconds: number;
  contentDurationSeconds: number; // may differ at 2x playback
  playbackSpeed: number;
  pagesDelta: number;
  chaptersCompleted: number;
  startLocation: string;
  endLocation: string;
  isManualCorrection?: boolean;
}

export interface ReadingHistoryEvent {
  id: string;
  bookId?: string;
  bookTitle?: string;
  type:
    | "BOOK_ADDED"
    | "READING_STARTED"
    | "LISTENING_STARTED"
    | "SESSION_COMPLETED"
    | "BOOK_COMPLETED"
    | "BOOK_ABANDONED"
    | "BOOK_RESUMED"
    | "REREAD_STARTED"
    | "RATING_ADDED"
    | "REVIEW_CREATED"
    | "JOURNAL_ENTRY_CREATED"
    | "ACHIEVEMENT_EARNED";
  summary: string;
  timestamp: string;
  format?: string;
  cycleNumber?: number;
}

export interface ReadingGoal {
  id: string;
  kind:
    | "annual_books"
    | "monthly_books"
    | "daily_pages"
    | "reading_minutes"
    | "listening_minutes"
    | "chapters_read"
    | "chapters_heard"
    | "weekly_days"
    | "genre_challenge"
    | "author_challenge"
    | "series_challenge"
    | "custom";
  label: string;
  target: number;
  current: number;
  unit: string;
  year: number;
  filterValue?: string;
}

export interface AchievementRecord {
  id: string;
  title: string;
  description: string;
  medallionKind: "coin" | "wax_seal" | "trophy" | "medallion";
  unlocked: boolean;
  unlockedAt?: string;
  progress: number;
  target: number;
}

// Domain 9 & 10: Bookmarks, Highlights, Annotations, Journal & Illustrated Reviews
export interface BookmarkRecord {
  id: string;
  bookId: string;
  cycleId: string;
  chapterIndex: number;
  chapterTitle: string;
  pageNumber?: number;
  audioTimestampSec?: number;
  label: string;
  note?: string;
  createdAt: string;
}

export interface HighlightRecord {
  id: string;
  bookId: string;
  cycleId: string;
  colorKey: "yellow" | "rose" | "sage" | "blue" | "lavender" | "peach";
  quoteText: string;
  chapterTitle: string;
  pageNumber?: number;
  audioTimestampSec?: number;
  annotation?: string;
  createdAt: string;
}

export interface JournalNoteRecord {
  id: string;
  bookId?: string;
  cycleId?: string;
  chapterTitle?: string;
  pageNumber?: number;
  audioTimestampSec?: number;
  title: string;
  body: string;
  tags: string[];
  linkedTranscriptionId?: string;
  createdAt: string;
  updatedAt: string;
}

export interface IllustratedReviewRecord {
  id: string;
  bookId: string;
  cycleId: string;
  themeId: string;
  palettePrimary: string;
  paletteSecondary: string;
  paperStyle: "cream" | "torn_parchment" | "graph" | "midnight_star";
  motifs: string[];
  headline: string;
  overview: string;
  whatILoved: string;
  myReview: string;
  favouriteMoments: string;
  characterReflections: string;
  whoShouldRead: string;
  finalThoughts: string;
  featuredQuote: string;
  recommended: boolean;
  rating: number;
  readingDatesLabel: string;
  version: number;
  createdAt: string;
  updatedAt: string;
}

// Domain 14: Voice Notes, Recordings & Live Speech-to-Text Documents
export interface TranscriptionSegment {
  segmentId: string;
  text: string;
  isFinal: boolean;
  startedAtMs: number;
  endedAtMs: number;
}

export interface TranscriptionRevision {
  id: string;
  kind:
    | "grammar_corrected"
    | "readability_improved"
    | "filler_removed"
    | "punctuated"
    | "paragraphed"
    | "summarized"
    | "key_points"
    | "bullet_points"
    | "translated"
    | "journal_entry"
    | "book_review"
    | "quotations"
    | "character_notes"
    | "chapter_summary";
  label: string;
  content: string;
  createdAt: string;
  provider: string;
}

export interface TranscriptionDocument {
  documentId: string;
  ownerId: string;
  recordOrigin: RecordOrigin;
  title: string;
  originalText: string; // NEVER overwritten by AI transformations
  currentEditedText: string;
  language: string;
  createdAt: string;
  updatedAt: string;
  bookId?: string;
  editionId?: string;
  chapter?: string;
  readingLocation?: string;
  audiobookTimestampSec?: number;
  readingCycleId?: string;
  recordingId?: string;
  mode: "live_dictation" | "audio_recording" | "audio_plus_text" | "imported_audio";
  durationSeconds: number;
  tags: string[];
  folderId: string;
  favorite: boolean;
  isDraft: boolean;
  removedAt?: string;
  revision: number;
  syncStatus: SyncState;
  sourceType: "microphone_live" | "media_recorder" | "imported_file";
  processingProvenance: string;
  segments: TranscriptionSegment[];
  aiRevisions: TranscriptionRevision[];
  audioMimeType?: string;
  audioDataUrl?: string; // stored locally or via approved storage ref
}

// Domain 15: Sanctuary, Reader, AI & Device Preferences
export interface SanctuaryConfig {
  nameplate: string;
  nameplateStyle: "brass" | "engraved_wood";
  environment: SanctuaryEnvironmentId;
  season: SeasonId;
  companion: CompanionId;
  wall: WallMaterialId;
  shelfWood: ShelfMaterialId;
  lightMode: LightTemperatureId;
  lightBrightness: number;
  plant: ReadingPlantType;
  plantStage: PlantGrowthStage;
  autoRoutine: "manual" | "time_of_day" | "reading_focus";
}

export interface ReaderPreferences {
  fontFamily: "Newsreader" | "Literata" | "EB Garamond" | "Lora" | "Inter" | "OpenDyslexic";
  fontSize: number;
  fontWeight: "400" | "500" | "600";
  lineSpacing: number;
  letterSpacing: number;
  paragraphSpacing: number;
  margins: number;
  textAlign: "left" | "justify";
  paragraphIndent: boolean;
  publisherFormatting: boolean;
  appearance: "white" | "warm_parchment" | "vintage_sepia" | "evening_library" | "amoled" | "soft_sage";
  mode: "conventional" | "immersive";
  pagination: "paginated" | "scroll";
  ambientSound: "silence" | "rain" | "fireplace" | "forest" | "wind" | "cafe";
  ambientVolume: number;
  duckOnNarration: boolean;
  highlightLabels: Record<string, string>;
  aiNarrationVoice: string;
  aiNarrationMode: "standard" | "expressive" | "character" | "narrator_dialogue" | "custom";
  narrationSpeed: number;
}

export interface AccountPreferences {
  themePreference: "light" | "dark" | "system" | "scheduled";
  annualBookGoal: number;
  weeklyReadingDays: number;
  readingPath: "reading" | "audiobooks" | "both" | "starting";
  motivations: string[];
  remindersEnabled: boolean;
  reminderDays: string[];
  reminderTime: string;
  quietHoursStart: string;
  quietHoursEnd: string;
  graphicsQuality: GraphicsQuality;
  reducedMotion: boolean;
  simplified2D: boolean;
  highContrast: boolean;
  largeText: boolean;
  colorBlindCharts: boolean;
  hapticsEnabled: boolean;
  defaultLibraryView: "spines" | "covers" | "list";
  homeActivityPosition: "top" | "middle" | "bottom";
  hiddenHomeSections: string[];
  aiEnabled: boolean;
  aiSpoilerProtection: boolean;
  aiAllowExternalProcessing: boolean;
  aiAutoMetadata: boolean;
  aiAutoSeries: boolean;
  speechLanguage: string;
  autoPunctuation: boolean;
  spokenCommandsEnabled: boolean;
  retainAudioInDictation: boolean;
  privacyProfilePublic: boolean;
  privacyShowValuation: boolean;
  privacyShowActivity: boolean;
}

// Domain 16 & 17: Notifications, Social, Clubs, Widgets, Sync, AI Jobs
export interface NotificationItem {
  id: string;
  category:
    | "Reading"
    | "Listening"
    | "Goals"
    | "Achievements"
    | "Social"
    | "Book Clubs"
    | "Synchronization"
    | "AI Generation"
    | "Transcription"
    | "System";
  title: string;
  body: string;
  targetScreen?: number;
  targetId?: string;
  read: boolean;
  createdAt: string;
  actionableError?: string;
}

export interface LiteraryCharacterProfile {
  id: string;
  name: string;
  aliases: string[];
  bookTitle: string;
  series?: string;
  author: string;
  appearance: string;
  personality: string;
  relationships: string;
  storyContext: string;
  spoilerThresholdPercent: number;
  verifiedSourceNote: string;
  suggestedFigurine: Partial<FigurineConfig>;
  userNotes: string[];
  savedQuotes: string[];
}

export interface BookClub {
  id: string;
  name: string;
  isPrivate: boolean;
  currentBookTitle: string;
  currentBookAuthor: string;
  scheduleLabel: string;
  memberNames: string[];
  candidates: { title: string; author: string; votes: number }[];
  discussions: {
    id: string;
    chapter: string;
    authorName: string;
    message: string;
    spoilerLocked: boolean;
    createdAt: string;
  }[];
}

export interface SocialReaderProfile {
  id: string;
  displayName: string;
  username: string;
  bio: string;
  sharedGenres: string[];
  favoriteBook: string;
  following: boolean;
  blocked: boolean;
  sanctuaryConfig: SanctuaryConfig;
  recordOrigin: RecordOrigin;
}

export type WidgetType =
  | "Personal Bookshelf"
  | "Currently Reading"
  | "Currently Listening"
  | "TBR Shelf"
  | "Completed Shelf"
  | "Favourites"
  | "Combined Activity"
  | "Reading Streak"
  | "Annual Goal"
  | "Reading Plant"
  | "Daily Quote"
  | "Voice Recorder"
  | "Speech-to-Text"
  | "Reading Calendar"
  | "Achievements"
  | "Reading Passport"
  | "Quick Add Book"
  | "Continue Reading"
  | "Continue Listening";

export interface WidgetConfig {
  id: string;
  type: WidgetType;
  size: "Small" | "Medium" | "Large";
  shelfId?: string;
  bookId?: string;
  cameraAngle: number;
  zoom: number;
  visibleLevels: number;
  showNameplate: boolean;
  theme: "match_app" | "daylight" | "evening";
  snapshotDataUrl?: string;
  snapshotRevision: number;
  updatedAt: string;
}

export interface AiJobRecord {
  id: string;
  moduleNumber: number;
  moduleName: string;
  title: string;
  status: "Queued" | "Processing" | "Waiting for Network" | "Awaiting Approval" | "Completed" | "Failed" | "Cancelled";
  progressPercent: number | null; // null = indeterminate
  resultSummary?: string;
  errorMessage?: string;
  createdAt: string;
  updatedAt: string;
}

export interface SyncOperation {
  opId: string;
  entityType: string;
  entityId: string;
  action: "upsert" | "delete";
  revision: number;
  createdAt: string;
  payload: unknown;
}

export interface FolderScanItem {
  id: string;
  relativePath: string;
  fileName: string;
  detectedType: "EPUB" | "PDF" | "AUDIO" | "IMAGE" | "METADATA" | "UNSUPPORTED" | "CORRUPTED";
  sizeBytes: number;
  sha256: string;
  groupedBookKey: string;
  titleGuess: string;
  authorGuess: string;
  seriesGuess?: string;
  chapterOrder?: number;
  duplicateOfBookId?: string;
  suggestedShelf?: string;
  selected: boolean;
  importMode: "attach_files" | "metadata_only";
  confidence: number;
  fileHandle?: File;
}
