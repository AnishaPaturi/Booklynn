export type PhaseId = "A" | "B" | "C" | "D" | "E" | "F" | "G" | "H" | "M";

export interface ScreenDefinition {
  number: number;
  id: string;
  title: string;
  phase: PhaseId;
  phaseLabel: string;
  category: string;
  description: string;
}

export const ALL_71_SCREENS: ScreenDefinition[] = [
  // Phase A — Entry and Authentication (1-5)
  { number: 1, id: "splash", title: "Splash", phase: "A", phaseLabel: "Phase A · Entry", category: "Entry", description: "3D closed book reveal & session check" },
  { number: 2, id: "landing", title: "Landing", phase: "A", phaseLabel: "Phase A · Entry", category: "Entry", description: "Interactive vintage 3D bookshelf showcase" },
  { number: 3, id: "auth", title: "Authentication", phase: "A", phaseLabel: "Phase A · Entry", category: "Entry", description: "Sign in, registration & password recovery" },
  { number: 4, id: "onboarding", title: "23-Step Onboarding", phase: "A", phaseLabel: "Phase A · Entry", category: "Entry", description: "Complete 23-step sanctuary & avatar onboarding" },
  { number: 5, id: "handoff", title: "Home Handoff", phase: "A", phaseLabel: "Phase A · Entry", category: "Entry", description: "Personalized sanctuary transition into Phase B" },

  // Phase B — Main Application (6-15)
  { number: 6, id: "home", title: "Home", phase: "B", phaseLabel: "Phase B · Library", category: "Primary", description: "Personalized 3D sanctuary, activity unit & quick actions" },
  { number: 7, id: "library", title: "Personal Library", phase: "B", phaseLabel: "Phase B · Library", category: "Primary", description: "3D Spines, Covers & List views with filters & batch actions" },
  { number: 8, id: "search", title: "Search", phase: "B", phaseLabel: "Phase B · Library", category: "Primary", description: "Scoped & natural-language library/catalogue search" },
  { number: 9, id: "discover", title: "Discover", phase: "B", phaseLabel: "Phase B · Library", category: "Primary", description: "Hybrid vintage bookstore & personalized recommendations" },
  { number: 10, id: "discover_books", title: "Discover Books", phase: "B", phaseLabel: "Phase B · Library", category: "Library", description: "Genre, series order & bulk series additions" },
  { number: 11, id: "favourites", title: "Favourites", phase: "B", phaseLabel: "Phase B · Library", category: "Library", description: "Dedicated 3D favourites shelf with brass nameplate" },
  { number: 12, id: "book_details", title: "Book Details", phase: "B", phaseLabel: "Phase B · Library", category: "Library", description: "Interactive 3D book preview, reading cycles & actions" },
  { number: 13, id: "add_book", title: "Add a Book", phase: "B", phaseLabel: "Phase B · Library", category: "Library", description: "8 import methods & mandatory R02 spine engine" },
  { number: 14, id: "manual_entry", title: "Manual Entry", phase: "B", phaseLabel: "Phase B · Library", category: "Library", description: "Validated manual book entry & draft protection" },
  { number: 15, id: "removal", title: "Removal & Recovery", phase: "B", phaseLabel: "Phase B · Library", category: "Library", description: "30-day recovery, file separation & animated shelf removal" },

  // Phase C — Bookshelves and Collections (16-24)
  { number: 16, id: "shelves", title: "Bookshelves Overview", phase: "C", phaseLabel: "Phase C · Shelves & 3D", category: "Primary", description: "3D automatic collections & custom bookshelves" },
  { number: 17, id: "shelf_studio", title: "Construction Studio", phase: "C", phaseLabel: "Phase C · Shelves & 3D", category: "Shelves", description: "8 shelf styles, 6 wood finishes & smart rules" },
  { number: 18, id: "individual_shelf", title: "Individual Bookshelf", phase: "C", phaseLabel: "Phase C · Shelves & 3D", category: "Shelves", description: "Multi-level 3D shelf, orientations & animated colour sorting" },
  { number: 19, id: "figurine_studio", title: "Decorations & Figurine Studio", phase: "C", phaseLabel: "Phase C · Shelves & 3D", category: "Shelves", description: "Articulated figurines, shelf-edge poses, fairy lights & AI editor" },
  { number: 20, id: "currently_reading", title: "Currently Reading", phase: "C", phaseLabel: "Phase C · Shelves & 3D", category: "Collections", description: "Active reading & listening progress with wax-seal completion" },
  { number: 21, id: "tbr", title: "TBR Queue", phase: "C", phaseLabel: "Phase C · Shelves & 3D", category: "Collections", description: "Prioritized TBR queue & AI Pick My Next Book" },
  { number: 22, id: "completed", title: "Completed", phase: "C", phaseLabel: "Phase C · Shelves & 3D", category: "Collections", description: "Wax-seal completed library & Read Again cycles" },
  { number: 23, id: "dnf", title: "Unfinished Stories (DNF)", phase: "C", phaseLabel: "Phase C · Shelves & 3D", category: "Collections", description: "Subdued Warm Academia DNF archive & resumption" },
  { number: 24, id: "dnf_freeze", title: "DNF Ice Cinematic", phase: "C", phaseLabel: "Phase C · Shelves & 3D", category: "Collections", description: "3D frost crystal growth & stopping-place preservation" },

  // Phase D — Reading Experience (25-29)
  { number: 25, id: "reading_hub", title: "Reading Hub", phase: "D", phaseLabel: "Phase D · Reading", category: "Reading", description: "Continue reading, EPUB/PDF import & bookmarks" },
  { number: 26, id: "hybrid_reader", title: "Hybrid Reader", phase: "D", phaseLabel: "Phase D · Reading", category: "Reading", description: "Conventional sharp text & 3D curved-page physical book" },
  { number: 27, id: "reader_custom", title: "Reader Customization", phase: "D", phaseLabel: "Phase D · Reading", category: "Reading", description: "Typography, 6 paper themes, 3D desk & ambient audio" },
  { number: 28, id: "journal", title: "Unified Journal", phase: "D", phaseLabel: "Phase D · Reading", category: "Reading", description: "Highlights, notes, voice transcripts, AI companion & illustrated reviews" },
  { number: 29, id: "reading_sessions", title: "Reading Sessions", phase: "D", phaseLabel: "Phase D · Reading", category: "Reading", description: "Active session tracking, focus timer & completion seal" },

  // Phase E — Audiobooks and Narration (30-39)
  { number: 30, id: "audiobook_hub", title: "Audiobook Hub", phase: "E", phaseLabel: "Phase E · Audio", category: "Audio", description: "Continue listening, queue, narrated ebooks & mini-player" },
  { number: 31, id: "audiobook_import", title: "Audiobook Import", phase: "E", phaseLabel: "Phase E · Audio", category: "Audio", description: "Multi-file audio import, track order & chapter grouping" },
  { number: 32, id: "audiobook_player", title: "Audiobook Player", phase: "E", phaseLabel: "Phase E · Audio", category: "Audio", description: "3D floating book player, waveform, speed & sleep timer" },
  { number: 33, id: "chapter_recognition", title: "Chapter Recognition", phase: "E", phaseLabel: "Phase E · Audio", category: "Audio", description: "Metadata & structure chapter recognition with split/merge" },
  { number: 34, id: "ai_narration", title: "AI & Full-Cast Narration", phase: "E", phaseLabel: "Phase E · Audio", category: "Audio", description: "Standard, expressive & multi-speaker dialogue synthesis" },
  { number: 35, id: "alignment", title: "Audiobook–Ebook Alignment", phase: "E", phaseLabel: "Phase E · Audio", category: "Audio", description: "Timestamp-to-text alignment & edition mismatch check" },
  { number: 36, id: "read_along", title: "Immersive Read-Along", phase: "E", phaseLabel: "Phase E · Audio", category: "Audio", description: "Synchronized narration highlighting & auto page turning" },
  { number: 37, id: "listening_env", title: "Listening Environment", phase: "E", phaseLabel: "Phase E · Audio", category: "Audio", description: "3D sanctuary scenes & cinematic story-aware ambience" },
  { number: 38, id: "audio_journal", title: "Audio Journal", phase: "E", phaseLabel: "Phase E · Audio", category: "Audio", description: "Timestamped audio bookmarks & instant voice reaction capture" },
  { number: 39, id: "listening_sessions", title: "Listening Sessions", phase: "E", phaseLabel: "Phase E · Audio", category: "Audio", description: "Actual vs content duration, sleep timer & spoiler-safe recap" },

  // Phase F — Statistics and Reading History (40-47)
  { number: 40, id: "statistics", title: "Statistics Dashboard", phase: "F", phaseLabel: "Phase F · Analytics", category: "Analytics", description: "KPI clay cards, date ranges & combined reading/listening" },
  { number: 41, id: "reading_analytics", title: "Reading Analytics", phase: "F", phaseLabel: "Phase F · Analytics", category: "Analytics", description: "Reading speed, format distribution & drill-down charts" },
  { number: 42, id: "listening_analytics", title: "Listening Analytics", phase: "F", phaseLabel: "Phase F · Analytics", category: "Analytics", description: "Speed distribution, narrators & non-double-counted hours" },
  { number: 43, id: "reading_history", title: "Reading History", phase: "F", phaseLabel: "Phase F · Analytics", category: "Analytics", description: "Chronological literary diary across cycles" },
  { number: 44, id: "goals", title: "Goals & Challenges", phase: "F", phaseLabel: "Phase F · Analytics", category: "Analytics", description: "3D annual goal shelf & growing reading plant stages" },
  { number: 45, id: "achievements", title: "Achievements", phase: "F", phaseLabel: "Phase F · Analytics", category: "Analytics", description: "3D trophy cabinet, medallions & milestone cinematics" },
  { number: 46, id: "calendar", title: "Calendar & Streaks", phase: "F", phaseLabel: "Phase F · Analytics", category: "Analytics", description: "Monthly calendar, annual heatmap & streak consistency" },
  { number: 47, id: "wrapped", title: "Wrapped & Insights", phase: "F", phaseLabel: "Phase F · Analytics", category: "Analytics", description: "Reading Wrapped, Valuation, 3D Museum, Time Capsule & Forecast" },

  // Phase G — Profile and Settings (48-52)
  { number: 48, id: "profile", title: "Profile", phase: "G", phaseLabel: "Phase G · Profile", category: "Primary", description: "Reader identity, 3D sanctuary, Passport & featured books" },
  { number: 49, id: "avatar_studio", title: "Avatar Studio", phase: "G", phaseLabel: "Phase G · Profile", category: "Profile", description: "Animated carousel selector, frames, titles & AI editor" },
  { number: 50, id: "personalization", title: "Personalization", phase: "G", phaseLabel: "Phase G · Profile", category: "Profile", description: "Theme, seasonal lighting, routines & AI interior designer" },
  { number: 51, id: "settings", title: "Settings", phase: "G", phaseLabel: "Phase G · Profile", category: "Profile", description: "Accessibility, graphics tiers, audio & notification schedules" },
  { number: 52, id: "account_privacy", title: "Account, Privacy & Storage", phase: "G", phaseLabel: "Phase G · Profile", category: "Profile", description: "Sessions, storage breakdown, personal asset vault & exports" },

  // Phase H — Additional Screens & Integrations (53-63)
  { number: 53, id: "widget_gallery", title: "Widget Gallery", phase: "H", phaseLabel: "Phase H · Ecosystem", category: "Widgets", description: "19 native widget previews & Android/iOS setup guide" },
  { number: 54, id: "shelf_widget_studio", title: "Bookshelf Widget Studio", phase: "H", phaseLabel: "Phase H · Ecosystem", category: "Widgets", description: "Render cached 3D shelf snapshots for native widgets" },
  { number: 55, id: "activity_widgets", title: "Activity & Voice Widgets", phase: "H", phaseLabel: "Phase H · Ecosystem", category: "Widgets", description: "Reading, listening, streak & quick-dictation widgets" },
  { number: 56, id: "social_discovery", title: "Social Discovery", phase: "H", phaseLabel: "Phase H · Ecosystem", category: "Social", description: "Discover consenting readers by shared tastes" },
  { number: 57, id: "community", title: "Community", phase: "H", phaseLabel: "Phase H · Ecosystem", category: "Social", description: "Shared read-only 3D sanctuaries & spoiler-protected feed" },
  { number: 58, id: "book_clubs", title: "Book Clubs & Buddy Reading", phase: "H", phaseLabel: "Phase H · Ecosystem", category: "Social", description: "Clubs, book voting, chapter discussions & 3D club room" },
  { number: 59, id: "notifications", title: "Notification Centre", phase: "H", phaseLabel: "Phase H · Ecosystem", category: "System", description: "Categorized alerts, deep links & sync error recovery" },
  { number: 60, id: "sharing_export", title: "Sharing & Export", phase: "H", phaseLabel: "Phase H · Ecosystem", category: "Export", description: "PNG, PDF, CSV, JSON, TXT, postcards & shelf showcases" },
  { number: 61, id: "booklynn_ai", title: "Central Booklynn AI", phase: "H", phaseLabel: "Phase H · Ecosystem", category: "AI", description: "Unified Gemini assistant connected to all 20 AI modules" },
  { number: 62, id: "backup_sync", title: "Backup, Recovery & Offline", phase: "H", phaseLabel: "Phase H · Ecosystem", category: "System", description: "Sync queue, conflict review, draft & 30-day book recovery" },
  { number: 63, id: "help_info", title: "Help & Info", phase: "H", phaseLabel: "Phase H · Ecosystem", category: "System", description: "Guides, build provenance, exhibition & share-to-Booklynn" },

  // Part III — Additional Mandatory Screens (64-71)
  { number: 64, id: "folder_scanner", title: "Intelligent Folder Scanner", phase: "M", phaseLabel: "Mandatory · Scanner & Voice", category: "Scanner", description: "Authorized folder enumeration, hashing & chapter grouping" },
  { number: 65, id: "scan_results", title: "Scan Results & Import", phase: "M", phaseLabel: "Mandatory · Scanner & Voice", category: "Scanner", description: "Duplicate review, format merging & selective import" },
  { number: 66, id: "voice_recorder", title: "Live Voice & Dictation Studio", phase: "M", phaseLabel: "Mandatory · Scanner & Voice", category: "Voice", description: "Real-time streaming speech-to-text, audio recording & auto-save" },
  { number: 67, id: "transcription_library", title: "Transcription Library", phase: "M", phaseLabel: "Mandatory · Scanner & Voice", category: "Voice", description: "Audio & transcript archive, folders & non-destructive edits" },
  { number: 68, id: "ai_audio_studio", title: "AI Audio & Transcription Studio", phase: "M", phaseLabel: "Mandatory · Scanner & Voice", category: "Voice", description: "Side-by-side AI revisions preserving original transcript" },
  { number: 69, id: "character_encyclopedia", title: "AI Character Encyclopedia", phase: "M", phaseLabel: "Mandatory · Scanner & Voice", category: "AI", description: "Spoiler-aware literary character discovery & figurine bridge" },
  { number: 70, id: "ai_jobs", title: "AI Generation & Processing", phase: "M", phaseLabel: "Mandatory · Scanner & Voice", category: "AI", description: "Persistent job queue, progress, approval & cancellation" },
  { number: 71, id: "ai_preferences", title: "AI Preferences & Providers", phase: "M", phaseLabel: "Mandatory · Scanner & Voice", category: "AI", description: "AI consent, privacy toggles, usage & live provider status" },
];

export const ALL_20_AI_MODULES = [
  { id: 1, name: "Book Recognition", description: "Identify books from title, author, ISBN, filename, cover, or spine." },
  { id: 2, name: "Folder Intelligence", description: "Classify files, group audio chapters, link formats, detect duplicates." },
  { id: 3, name: "Spine Intelligence", description: "R02 4-tier spine discovery, segmentation, perspective & texture pipeline." },
  { id: 4, name: "Recommendations", description: "Personalized TBR & catalogue recommendations grounded in history." },
  { id: 5, name: "Reading Companion", description: "Spoiler-bounded passage explanation, vocabulary, recaps & timelines." },
  { id: 6, name: "Literary Character Intelligence", description: "Grounded character profiles linked to Encyclopedia & Figurine Studio." },
  { id: 7, name: "3D Figurine Intelligence", description: "Conversational pose, attire, accessory & placement commands." },
  { id: 8, name: "Audiobook Processing", description: "Chapter boundary recognition, track grouping & audio-text alignment." },
  { id: 9, name: "Full-Cast Narration", description: "Dialogue speaker identification & multi-voice narration casting." },
  { id: 10, name: "Intelligent Read-Along", description: "Timestamp-to-text alignment, highlighting & automatic page turns." },
  { id: 11, name: "Live Speech-to-Text & Voice", description: "Streaming dictation separated from optional Gemini post-processing." },
  { id: 12, name: "Journal Intelligence", description: "Semantic search, theme extraction & reaction summaries across notes." },
  { id: 13, name: "Illustrated Review Intelligence", description: "Book-themed scrapbook layout synthesis & conversational editing." },
  { id: 14, name: "Interior Designer", description: "Conversational sanctuary lighting, palette & decoration styling." },
  { id: 15, name: "Bookshelf Organizer", description: "Deterministic colour/height/series arrangement with collision checks." },
  { id: 16, name: "Analytics Intelligence", description: "Explain genuine statistics, reading pace & completion forecasts." },
  { id: 17, name: "Reader Identity Intelligence", description: "Playful literary personalities, titles & avatar styling suggestions." },
  { id: 18, name: "Creative Studio", description: "Postcards, quotation cards, Wrapped & Time Capsule curation." },
  { id: 19, name: "Intelligent Search", description: "Natural-language filtering across library, journal & transcripts." },
  { id: 20, name: "Central Conversational Assistant", description: "Unified Gemini function-calling orchestrator with preview approvals." },
] as const;
