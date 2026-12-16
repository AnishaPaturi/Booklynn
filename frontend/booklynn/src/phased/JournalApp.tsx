import React, { useCallback, useEffect, useMemo, useState } from "react";
import {
  ActivityIndicator,
  Modal,
  Pressable,
  ScrollView,
  Text,
  TextInput,
  View,
  useWindowDimensions,
} from "react-native";
import { randomUUID } from "expo-crypto";
import { api, OfflineError } from "../api";
import { palette } from "../model";
import { Jacket } from "../library/Volume";
import { clean, statuses, type Book, type Status } from "../library/model";
import type { Attachment } from "../library/Reader";
import { HIGHLIGHT_SWATCHES } from "./defaults";
import { enqueueSyncMutation, loadCachedJson, saveCachedJson } from "./offline";
import { VoiceNotesRecorder } from "./VoiceNotesRecorder";
import { AiAssistantSheet } from "./AiAssistantSheet";
import type {
  AnnotationEntry,
  BookNoteEntry,
  BookmarkEntry,
  HighlightColorKey,
  HighlightEntry,
  IllustratedReviewRecord,
  ReaderPreferences,
  ReadingLocationAnchor,
  VoiceNoteEntry,
} from "./types";

type BookCountRow = {
  book_id: string;
  bookmarks_count: number;
  highlights_count: number;
  annotations_count: number;
  voice_notes_count: number;
  notes_count: number;
  reviews_count: number;
  last_journal_at: string;
};

type BookJournalPayload = {
  bookId: string;
  bookmarks: BookmarkEntry[];
  highlights: HighlightEntry[];
  annotations: AnnotationEntry[];
  voiceNotes: VoiceNoteEntry[];
  notes: BookNoteEntry[];
  illustratedReviews: IllustratedReviewRecord[];
  cycles: {
    id: string;
    started_at?: string;
    completed_at?: string;
    previous_status: string;
    page_number: number;
    stars?: number;
    review?: string;
  }[];
  positions: {
    book_file_id?: string | null;
    location_type: string;
    location_value: string;
    page_number?: number | null;
    chapter_title?: string | null;
    chapter_index?: number | null;
  }[];
};

type JournalCategory =
  | "bookmarks"
  | "highlights"
  | "annotations"
  | "voiceNotes"
  | "notes"
  | "reviews"
  | "all";

type Props = {
  token: string;
  userId: string;
  dark: boolean;
  books: Book[];
  prefs: ReaderPreferences;
  selectedBook?: Book;
  onSelectBook: (book?: Book) => void;
  onUpdatePrefs: (next: ReaderPreferences) => void;
  onOpenReaderAt: (book: Book, anchor?: ReadingLocationAnchor) => void;
  onOpenImport: (book: Book) => void;
  onOpenReviewCollection: () => void;
  onOpenReviewStudio: (book: Book, existing?: IllustratedReviewRecord) => void;
};

const NOTE_CATEGORIES = [
  "CHARACTER_OBSERVATION",
  "READING_REACTION",
  "THEORY",
  "QUESTION",
  "CHAPTER_SUMMARY",
  "REFLECTION",
];

export function JournalApp({
  token,
  userId,
  dark,
  books,
  prefs,
  selectedBook,
  onSelectBook,
  onUpdatePrefs,
  onOpenReaderAt,
  onOpenImport,
  onOpenReviewCollection,
  onOpenReviewStudio,
}: Props) {
  const c = palette(dark);
  const { width } = useWindowDimensions();
  const wide = width >= 860;

  // Main Journal state
  const [counts, setCounts] = useState<Record<string, BookCountRow>>({});
  const [viewMode, setViewMode] = useState<"grid" | "list">("grid");
  const [search, setSearch] = useState("");
  const [statusFilter, setStatusFilter] = useState<string>("All");
  const [typeFilter, setTypeFilter] = useState<string>("All");
  const [sortBy, setSortBy] = useState<
    "recent" | "title" | "author" | "series" | "completed"
  >("recent");
  const [loading, setLoading] = useState(true);
  const [notice, setNotice] = useState("");

  // Book Journal state
  const [bookJournal, setBookJournal] = useState<BookJournalPayload | null>(null);
  const [bookFiles, setBookFiles] = useState<Attachment[]>([]);
  const [activeTab, setActiveTab] = useState<JournalCategory>("highlights");
  const [entrySearch, setEntrySearch] = useState("");
  const [highlightColorFilter, setHighlightColorFilter] = useState<string>("All");

  // Note editor & discard protection
  const [noteTitle, setNoteTitle] = useState("");
  const [noteBody, setNoteBody] = useState("");
  const [noteCategory, setNoteCategory] = useState("REFLECTION");
  const [noteChapter, setNoteChapter] = useState("");
  const [editingNote, setEditingNote] = useState<BookNoteEntry | null>(null);
  const [noteFormOpen, setNoteFormOpen] = useState(false);
  const [discardModal, setDiscardModal] = useState(false);

  // Bookmark / Highlight edit modals
  const [bmLabel, setBmLabel] = useState("");
  const [bmPage, setBmPage] = useState("");
  const [bmFormOpen, setBmFormOpen] = useState(false);
  const [editingHighlight, setEditingHighlight] = useState<HighlightEntry | null>(null);
  const [hlNoteDraft, setHlNoteDraft] = useState("");

  // Missing file restoration notice
  const [missingFileNotice, setMissingFileNotice] = useState(false);

  // AI assistant modal from book journal
  const [aiOpen, setAiOpen] = useState(false);

  const loadSummary = useCallback(async () => {
    setLoading(true);
    try {
      const res = await api<{ bookCounts: BookCountRow[] }>("/journal", token);
      const map: Record<string, BookCountRow> = {};
      for (const r of res.bookCounts || []) map[r.book_id] = r;
      setCounts(map);
      await saveCachedJson(userId, "journal_counts", map);
    } catch (e) {
      if (e instanceof OfflineError) {
        const cached = await loadCachedJson<Record<string, BookCountRow>>(
          userId,
          "journal_counts",
        );
        if (cached) setCounts(cached);
        setNotice("Offline: showing cached Journal counts.");
      }
    } finally {
      setLoading(false);
    }
  }, [token, userId]);

  const loadBookJournal = useCallback(
    async (bookId: string) => {
      setLoading(true);
      setMissingFileNotice(false);
      try {
        const [j, files] = await Promise.all([
          api<BookJournalPayload>(`/journal/books/${bookId}`, token),
          api<Attachment[]>(`/books/${bookId}/files`, token).catch(() => []),
        ]);
        setBookJournal(j);
        setBookFiles(files);
        await saveCachedJson(userId, `book_journal_${bookId}`, j);
      } catch (e) {
        if (e instanceof OfflineError) {
          const cached = await loadCachedJson<BookJournalPayload>(
            userId,
            `book_journal_${bookId}`,
          );
          if (cached) setBookJournal(cached);
          setNotice("Offline: viewing cached Book Journal. New notes will queue to sync.");
        } else {
          setNotice(e instanceof Error ? e.message : "Could not load book journal.");
        }
      } finally {
        setLoading(false);
      }
    },
    [token, userId],
  );

  useEffect(() => {
    void loadSummary();
  }, [loadSummary]);

  useEffect(() => {
    if (selectedBook) {
      void loadBookJournal(selectedBook.id);
    } else {
      setBookJournal(null);
    }
  }, [selectedBook, loadBookJournal]);

  const filteredBooks = useMemo(() => {
    const q = clean(search);
    const list = books.filter((b) => {
      if (statusFilter !== "All" && b.readingStatus !== statusFilter) return false;
      const cnt = counts[b.id];
      if (typeFilter === "Bookmarks" && !(cnt?.bookmarks_count > 0)) return false;
      if (typeFilter === "Highlights" && !(cnt?.highlights_count > 0)) return false;
      if (typeFilter === "Annotations" && !(cnt?.annotations_count > 0)) return false;
      if (typeFilter === "Voice Notes" && !(cnt?.voice_notes_count > 0)) return false;
      if (typeFilter === "Notes" && !(cnt?.notes_count > 0)) return false;
      if (typeFilter === "Reviews" && !(cnt?.reviews_count > 0)) return false;
      if (!q) return true;
      return (
        clean(b.title).includes(q) ||
        clean(b.author).includes(q) ||
        clean(b.series).includes(q)
      );
    });
    return list.sort((a, b) => {
      if (sortBy === "title") return a.title.localeCompare(b.title);
      if (sortBy === "author") return a.author.localeCompare(b.author);
      if (sortBy === "series") return (a.series || "~").localeCompare(b.series || "~");
      if (sortBy === "completed")
        return (b.completedAt || "").localeCompare(a.completedAt || "");
      return (
        counts[b.id]?.last_journal_at ||
        b.coverUpdatedAt ||
        b.createdAt
      ).localeCompare(
        counts[a.id]?.last_journal_at || a.coverUpdatedAt || a.createdAt,
      );
    });
  }, [books, counts, search, statusFilter, typeFilter, sortBy]);

  function openPassage(
    b: Book,
    locType: string,
    locValue: string,
    pageNum?: number | null,
    chIdx?: number | null,
    chTitle?: string | null,
  ) {
    const ebookFiles = bookFiles.filter((f) =>
      ["EPUB", "PDF", "TXT"].includes(f.fileFormat.toUpperCase()),
    );
    if (!ebookFiles.length) {
      setMissingFileNotice(true);
      return;
    }
    onOpenReaderAt(b, {
      format: locType === "PDF_PAGE" ? "PDF" : "EPUB",
      bookId: b.id,
      bookFileId: ebookFiles[0].id,
      chapterIndex: chIdx || 0,
      chapterTitle: chTitle || undefined,
      cfi: locType === "EPUB_CFI" ? locValue : undefined,
      pageNumber: pageNum || undefined,
      progressPercentage: 0,
    });
  }

  async function saveStandaloneNote() {
    if (!selectedBook || !noteBody.trim()) return;
    const clientId = randomUUID();
    const payloadBody = {
      title: noteTitle.trim() || "Reading Note",
      content: noteBody.trim(),
      noteCategory,
      chapterTitle: noteChapter.trim() || null,
      clientId,
    };
    try {
      if (editingNote) {
        await api(
          `/journal/books/${selectedBook.id}/notes/${editingNote.id}`,
          token,
          payloadBody,
          undefined,
          false,
          "PATCH",
        );
      } else {
        await api(`/journal/books/${selectedBook.id}/notes`, token, payloadBody);
      }
      setNoteFormOpen(false);
      setEditingNote(null);
      setNoteTitle("");
      setNoteBody("");
      setNoteChapter("");
      await loadBookJournal(selectedBook.id);
      await loadSummary();
    } catch (e) {
      if (e instanceof OfflineError) {
        await enqueueSyncMutation({
          id: clientId,
          userId,
          method: "POST",
          path: `/journal/books/${selectedBook.id}/notes`,
          body: payloadBody,
          createdAt: new Date().toISOString(),
          description: `Note in ${selectedBook.title}`,
        });
        setNoteFormOpen(false);
        setNotice("Offline: note queued and will synchronize when reconnected.");
      } else {
        setNotice(e instanceof Error ? e.message : "Could not save note.");
      }
    }
  }

  async function deleteEntry(kind: "bookmarks" | "highlights" | "annotations" | "notes", entryId: string) {
    if (!selectedBook) return;
    try {
      const path =
        kind === "annotations"
          ? `/annotations/${entryId}`
          : `/books/${selectedBook.id}/${kind}/${entryId}`;
      await api(path, token, undefined, undefined, false, "DELETE");
      await loadBookJournal(selectedBook.id);
      await loadSummary();
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not delete entry.");
    }
  }

  async function createManualBookmark() {
    if (!selectedBook) return;
    const p = Number(bmPage) || 1;
    try {
      await api(`/journal/books/${selectedBook.id}/bookmarks`, token, {
        bookFileId: bookFiles[0]?.id || null,
        label: bmLabel.trim() || `Page ${p}`,
        locationType: bookFiles[0]?.fileFormat === "PDF" ? "PDF_PAGE" : "PHYSICAL_PAGE",
        locationValue: `page=${p}`,
        pageNumber: p,
        clientId: randomUUID(),
      });
      setBmFormOpen(false);
      setBmLabel("");
      setBmPage("");
      await loadBookJournal(selectedBook.id);
      await loadSummary();
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not create bookmark.");
    }
  }

  async function saveHighlightEdit(color?: HighlightColorKey, toggleFav?: boolean) {
    if (!selectedBook || !editingHighlight) return;
    try {
      await api(
        `/journal/books/${selectedBook.id}/highlights/${editingHighlight.id}`,
        token,
        {
          color: color || editingHighlight.color,
          annotationNote: hlNoteDraft,
          isFavoriteQuote: toggleFav !== undefined ? toggleFav : editingHighlight.is_favorite_quote,
        },
        undefined,
        false,
        "PATCH",
      );
      setEditingHighlight(null);
      await loadBookJournal(selectedBook.id);
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not update highlight.");
    }
  }

  const cardStyle = {
    backgroundColor: c.paper,
    borderRadius: 11,
    borderWidth: 1,
    borderColor: c.line,
    padding: 14,
    gap: 8,
  };

  // ==================== INDIVIDUAL BOOK JOURNAL VIEW ====================
  if (selectedBook) {
    const j = bookJournal;
    const q = clean(entrySearch);
    const bookmarks = (j?.bookmarks || []).filter(
      (b) => !q || clean(b.label || "").includes(q) || clean(b.note || "").includes(q),
    );
    const highlights = (j?.highlights || []).filter(
      (h) =>
        (highlightColorFilter === "All" || h.color === highlightColorFilter) &&
        (!q || clean(h.selected_text).includes(q) || clean(h.annotation_note || "").includes(q)),
    );
    const annotations = (j?.annotations || []).filter(
      (a) => !q || clean(a.selected_text || "").includes(q) || clean(a.note_text || "").includes(q),
    );
    const voiceNotes = (j?.voiceNotes || []).filter(
      (v) => !q || clean(v.title).includes(q) || clean(v.transcript || "").includes(q),
    );
    const notes = (j?.notes || []).filter(
      (n) => !q || clean(n.title).includes(q) || clean(n.content).includes(q),
    );
    const reviews = j?.illustratedReviews || [];

    const tabs: { id: JournalCategory; label: string; count: number }[] = [
      { id: "bookmarks", label: "Bookmarks", count: j?.bookmarks.length || 0 },
      { id: "highlights", label: "Highlights", count: j?.highlights.length || 0 },
      { id: "annotations", label: "Annotations", count: j?.annotations.length || 0 },
      { id: "voiceNotes", label: "Voice Notes", count: j?.voiceNotes.length || 0 },
      { id: "notes", label: "Notes", count: j?.notes.length || 0 },
      { id: "reviews", label: "Illustrated Review", count: reviews.length },
      {
        id: "all",
        label: "All Entries",
        count:
          (j?.bookmarks.length || 0) +
          (j?.highlights.length || 0) +
          (j?.annotations.length || 0) +
          (j?.voiceNotes.length || 0) +
          (j?.notes.length || 0),
      },
    ];

    return (
      <View style={{ gap: 14 }}>
        <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 8 }}>
          <Pressable
            onPress={() => onSelectBook(undefined)}
            style={{ paddingHorizontal: 12, paddingVertical: 8, backgroundColor: c.well, borderRadius: 8 }}
          >
            <Text style={{ color: c.ink, fontSize: 13 }}>‹ All Book Journals</Text>
          </Pressable>
          <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
            <Pressable
              onPress={() => setAiOpen(true)}
              style={{ paddingHorizontal: 12, paddingVertical: 8, backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 8 }}
            >
              <Text style={{ color: c.ink, fontSize: 13 }}>Ask AI Companion</Text>
            </Pressable>
            <Pressable
              onPress={() => onOpenReviewStudio(selectedBook, reviews[0])}
              style={{ paddingHorizontal: 12, paddingVertical: 8, backgroundColor: c.brass, borderRadius: 8 }}
            >
              <Text style={{ color: "#241812", fontSize: 13, fontWeight: "600" }}>
                {reviews.length ? "Open Illustrated Review" : "Create Illustrated Review"}
              </Text>
            </Pressable>
          </View>
        </View>

        {/* Book Header */}
        <View style={{ ...cardStyle, flexDirection: "row", gap: 14, alignItems: "center" }}>
          <Jacket book={selectedBook} token={token} width={72} />
          <View style={{ flex: 1, gap: 4 }}>
            <Text style={{ fontFamily: "Title", fontSize: 25, color: c.ink }}>{selectedBook.title}</Text>
            <Text style={{ fontFamily: "Body", fontSize: 14, color: c.body }}>{selectedBook.author}</Text>
            <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
              {statuses[selectedBook.readingStatus]}
              {selectedBook.series ? ` · ${selectedBook.series}` : ""}
              {j?.cycles.length ? ` · ${j.cycles.length} prior reading cycle(s)` : ""}
            </Text>
          </View>
        </View>

        {missingFileNotice && (
          <View style={{ ...cardStyle, borderColor: c.brass, backgroundColor: c.well }}>
            <Text style={{ fontFamily: "Body", fontSize: 13, color: c.ink }}>
              No offline or attached ebook file is currently linked to this book. Your saved passage and Journal entries remain intact.
            </Text>
            <Pressable
              onPress={() => onOpenImport(selectedBook)}
              style={{ alignSelf: "flex-start", backgroundColor: c.accent, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}
            >
              <Text style={{ color: "#fffaf1", fontSize: 13 }}>Restore / Attach Ebook File</Text>
            </Pressable>
          </View>
        )}

        {!!notice && (
          <Pressable onPress={() => setNotice("")} style={{ padding: 10, backgroundColor: c.well, borderRadius: 8 }}>
            <Text style={{ color: c.ink, fontSize: 13 }}>{notice}</Text>
          </Pressable>
        )}

        {/* Dedicated Category Tabs */}
        <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 7 }}>
          {tabs.map((t) => (
            <Pressable
              key={t.id}
              onPress={() => setActiveTab(t.id)}
              style={{
                paddingHorizontal: 12,
                paddingVertical: 8,
                borderRadius: 9,
                backgroundColor: activeTab === t.id ? c.accent : c.paper,
                borderWidth: 1,
                borderColor: activeTab === t.id ? c.accent : c.line,
              }}
            >
              <Text style={{ color: activeTab === t.id ? "#fffaf1" : c.ink, fontSize: 13 }}>
                {t.label} ({t.count})
              </Text>
            </Pressable>
          ))}
        </ScrollView>

        <TextInput
          value={entrySearch}
          onChangeText={setEntrySearch}
          placeholder="Search inside this book's Journal…"
          placeholderTextColor={c.meta}
          style={{ backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, borderRadius: 9, padding: 10, color: c.ink }}
        />

        {loading && <ActivityIndicator color={c.brass} />}

        {/* 1. BOOKMARKS */}
        {(activeTab === "bookmarks" || activeTab === "all") && (
          <View style={{ gap: 8 }}>
            <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center" }}>
              <Text style={{ fontFamily: "Title", fontSize: 20, color: c.ink }}>Bookmarks ({bookmarks.length})</Text>
              <Pressable onPress={() => setBmFormOpen(true)} style={{ backgroundColor: c.well, paddingHorizontal: 11, paddingVertical: 7, borderRadius: 8 }}>
                <Text style={{ color: c.ink, fontSize: 12 }}>+ Add Bookmark</Text>
              </Pressable>
            </View>
            {!bookmarks.length && activeTab === "bookmarks" && (
              <Text style={{ color: c.meta, fontSize: 13 }}>No bookmarks recorded for this book yet.</Text>
            )}
            {bookmarks.map((bm) => (
              <View key={bm.id} style={cardStyle}>
                <Pressable
                  onPress={() =>
                    openPassage(selectedBook, bm.location_type, bm.location_value, bm.page_number, bm.chapter_index, bm.chapter_title)
                  }
                >
                  <Text style={{ fontFamily: "Title", fontSize: 17, color: c.ink }}>
                    🔖 {bm.label || "Bookmark"}
                  </Text>
                  <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
                    {bm.chapter_title || (bm.page_number ? `Page ${bm.page_number}` : bm.location_value)} · {bm.created_at.slice(0, 10)}
                  </Text>
                  {!!bm.note && <Text style={{ color: c.body, fontSize: 13, marginTop: 4 }}>{bm.note}</Text>}
                </Pressable>
                <View style={{ flexDirection: "row", gap: 8 }}>
                  <Pressable
                    onPress={() =>
                      openPassage(selectedBook, bm.location_type, bm.location_value, bm.page_number, bm.chapter_index, bm.chapter_title)
                    }
                    style={{ backgroundColor: c.well, paddingHorizontal: 10, paddingVertical: 6, borderRadius: 6 }}
                  >
                    <Text style={{ color: c.ink, fontSize: 12 }}>Jump to Location</Text>
                  </Pressable>
                  <Pressable
                    onPress={() => void deleteEntry("bookmarks", bm.id)}
                    style={{ backgroundColor: "#7A2E2422", paddingHorizontal: 10, paddingVertical: 6, borderRadius: 6 }}
                  >
                    <Text style={{ color: c.accent, fontSize: 12 }}>Delete</Text>
                  </Pressable>
                </View>
              </View>
            ))}
          </View>
        )}

        {/* 2. HIGHLIGHTS */}
        {(activeTab === "highlights" || activeTab === "all") && (
          <View style={{ gap: 8 }}>
            <Text style={{ fontFamily: "Title", fontSize: 20, color: c.ink }}>Highlights ({highlights.length})</Text>
            {activeTab === "highlights" && (
              <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 6 }}>
                {["All", ...(Object.keys(HIGHLIGHT_SWATCHES) as HighlightColorKey[])].map((col) => (
                  <Pressable
                    key={col}
                    onPress={() => setHighlightColorFilter(col)}
                    style={{
                      paddingHorizontal: 10,
                      paddingVertical: 6,
                      borderRadius: 14,
                      backgroundColor: highlightColorFilter === col ? c.accent : c.well,
                    }}
                  >
                    <Text style={{ color: highlightColorFilter === col ? "#fff" : c.ink, fontSize: 12 }}>
                      {col === "All" ? "All Colours" : prefs.highlightLabels[col as HighlightColorKey] || col}
                    </Text>
                  </Pressable>
                ))}
              </ScrollView>
            )}
            {!highlights.length && activeTab === "highlights" && (
              <Text style={{ color: c.meta, fontSize: 13 }}>No highlights captured yet. Long-press any passage in the reader to highlight it.</Text>
            )}
            {highlights.map((h) => {
              const sw = HIGHLIGHT_SWATCHES[h.color as HighlightColorKey] || HIGHLIGHT_SWATCHES.YELLOW;
              return (
                <View key={h.id} style={{ ...cardStyle, borderLeftWidth: 4, borderLeftColor: sw.border }}>
                  <Pressable
                    onPress={() =>
                      openPassage(selectedBook, h.location_type, h.start_location, h.page_number, h.chapter_index, h.chapter_title)
                    }
                  >
                    <Text style={{ fontFamily: "Italic", fontSize: 15, color: c.ink, lineHeight: 22 }}>
                      “{h.selected_text}”
                    </Text>
                    <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta, marginTop: 4 }}>
                      {h.custom_label || prefs.highlightLabels[h.color as HighlightColorKey] || h.color}
                      {h.is_favorite_quote ? " · ★ Favourite Quote" : ""}
                      {h.chapter_title ? ` · ${h.chapter_title}` : h.page_number ? ` · Page ${h.page_number}` : ""}
                    </Text>
                    {!!h.annotation_note && (
                      <Text style={{ fontFamily: "Body", fontSize: 13, color: c.body, marginTop: 4 }}>
                        ✎ {h.annotation_note}
                      </Text>
                    )}
                  </Pressable>
                  <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
                    <Pressable
                      onPress={() => {
                        setEditingHighlight(h);
                        setHlNoteDraft(h.annotation_note || "");
                      }}
                      style={{ backgroundColor: c.well, paddingHorizontal: 10, paddingVertical: 6, borderRadius: 6 }}
                    >
                      <Text style={{ color: c.ink, fontSize: 12 }}>Edit</Text>
                    </Pressable>
                    <Pressable
                      onPress={() =>
                        openPassage(selectedBook, h.location_type, h.start_location, h.page_number, h.chapter_index, h.chapter_title)
                      }
                      style={{ backgroundColor: c.well, paddingHorizontal: 10, paddingVertical: 6, borderRadius: 6 }}
                    >
                      <Text style={{ color: c.ink, fontSize: 12 }}>Open Passage</Text>
                    </Pressable>
                    <Pressable
                      onPress={() => void deleteEntry("highlights", h.id)}
                      style={{ backgroundColor: "#7A2E2422", paddingHorizontal: 10, paddingVertical: 6, borderRadius: 6 }}
                    >
                      <Text style={{ color: c.accent, fontSize: 12 }}>Delete</Text>
                    </Pressable>
                  </View>
                </View>
              );
            })}
          </View>
        )}

        {/* 3. ANNOTATIONS */}
        {(activeTab === "annotations" || activeTab === "all") && (
          <View style={{ gap: 8 }}>
            <Text style={{ fontFamily: "Title", fontSize: 20, color: c.ink }}>Annotations ({annotations.length})</Text>
            {!annotations.length && activeTab === "annotations" && (
              <Text style={{ color: c.meta, fontSize: 13 }}>No passage-linked annotations yet.</Text>
            )}
            {annotations.map((a) => (
              <View key={a.id} style={cardStyle}>
                {!!a.selected_text && (
                  <Text style={{ fontFamily: "Italic", fontSize: 13, color: c.meta }}>“{a.selected_text}”</Text>
                )}
                <Text style={{ fontFamily: "Body", fontSize: 14, color: c.ink }}>{a.note_text}</Text>
                <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
                  {a.chapter_title || (a.page_number ? `Page ${a.page_number}` : a.type)} · {a.created_at.slice(0, 10)}
                </Text>
                <Pressable
                  onPress={() => void deleteEntry("annotations", a.id)}
                  style={{ alignSelf: "flex-start", backgroundColor: "#7A2E2422", paddingHorizontal: 10, paddingVertical: 6, borderRadius: 6 }}
                >
                  <Text style={{ color: c.accent, fontSize: 12 }}>Delete</Text>
                </Pressable>
              </View>
            ))}
          </View>
        )}

        {/* 4. VOICE NOTES */}
        {(activeTab === "voiceNotes" || activeTab === "all") && (
          <View style={{ gap: 8 }}>
            <Text style={{ fontFamily: "Title", fontSize: 20, color: c.ink }}>Voice Notes ({voiceNotes.length})</Text>
            <VoiceNotesRecorder
              token={token}
              dark={dark}
              bookId={selectedBook.id}
              voiceNotes={voiceNotes}
              onChanged={async () => {
                await loadBookJournal(selectedBook.id);
                await loadSummary();
              }}
            />
          </View>
        )}

        {/* 5. STANDALONE NOTES */}
        {(activeTab === "notes" || activeTab === "all") && (
          <View style={{ gap: 8 }}>
            <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center" }}>
              <Text style={{ fontFamily: "Title", fontSize: 20, color: c.ink }}>Personal Notes ({notes.length})</Text>
              <Pressable
                onPress={() => {
                  setEditingNote(null);
                  setNoteTitle("");
                  setNoteBody("");
                  setNoteCategory("REFLECTION");
                  setNoteChapter("");
                  setNoteFormOpen(true);
                }}
                style={{ backgroundColor: c.accent, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}
              >
                <Text style={{ color: "#fffaf1", fontSize: 12 }}>+ Write Note</Text>
              </Pressable>
            </View>
            {!notes.length && activeTab === "notes" && (
              <Text style={{ color: c.meta, fontSize: 13 }}>Record character observations, theories, chapter summaries, or personal reflections here.</Text>
            )}
            {notes.map((n) => (
              <View key={n.id} style={cardStyle}>
                <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center" }}>
                  <Text style={{ fontFamily: "Title", fontSize: 18, color: c.ink }}>{n.title}</Text>
                  <Text style={{ fontFamily: "Mono", fontSize: 10, color: n.is_ai_generated ? c.brass : c.meta }}>
                    {n.is_ai_generated ? "AI-ASSISTED NOTE" : n.note_category.replaceAll("_", " ")}
                  </Text>
                </View>
                {!!n.chapter_title && (
                  <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>{n.chapter_title}</Text>
                )}
                <Text style={{ fontFamily: "Body", fontSize: 14, color: c.body, lineHeight: 20 }}>{n.content}</Text>
                <View style={{ flexDirection: "row", gap: 8 }}>
                  <Pressable
                    onPress={() => {
                      setEditingNote(n);
                      setNoteTitle(n.title);
                      setNoteBody(n.content);
                      setNoteCategory(n.note_category || "REFLECTION");
                      setNoteChapter(n.chapter_title || "");
                      setNoteFormOpen(true);
                    }}
                    style={{ backgroundColor: c.well, paddingHorizontal: 10, paddingVertical: 6, borderRadius: 6 }}
                  >
                    <Text style={{ color: c.ink, fontSize: 12 }}>Edit</Text>
                  </Pressable>
                  <Pressable
                    onPress={() => void deleteEntry("notes", n.id)}
                    style={{ backgroundColor: "#7A2E2422", paddingHorizontal: 10, paddingVertical: 6, borderRadius: 6 }}
                  >
                    <Text style={{ color: c.accent, fontSize: 12 }}>Delete</Text>
                  </Pressable>
                </View>
              </View>
            ))}
          </View>
        )}

        {/* 6. AI ILLUSTRATED REVIEWS */}
        {(activeTab === "reviews" || activeTab === "all") && (
          <View style={{ gap: 8 }}>
            <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center" }}>
              <Text style={{ fontFamily: "Title", fontSize: 20, color: c.ink }}>
                AI Illustrated Review Pages ({reviews.length})
              </Text>
              <Pressable
                onPress={() => onOpenReviewStudio(selectedBook)}
                style={{ backgroundColor: c.brass, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}
              >
                <Text style={{ color: "#241812", fontSize: 12, fontWeight: "600" }}>+ New Review Page</Text>
              </Pressable>
            </View>
            {!reviews.length ? (
              <View style={cardStyle}>
                <Text style={{ color: c.body, fontSize: 13 }}>
                  Create a personalized portrait scrapbook review page grounded in your highlights, annotations, and notes for “{selectedBook.title}”.
                </Text>
              </View>
            ) : (
              reviews.map((rev) => (
                <View key={rev.id} style={cardStyle}>
                  <Text style={{ fontFamily: "Title", fontSize: 19, color: c.ink }}>
                    {rev.title_heading} · v{rev.version}
                  </Text>
                  <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
                    Scope: {rev.source_scope} · Status: {rev.generation_status}
                    {rev.rating_stars != null ? ` · ${rev.rating_stars} ★` : ""}
                  </Text>
                  <Pressable
                    onPress={() => onOpenReviewStudio(selectedBook, rev)}
                    style={{ alignSelf: "flex-start", backgroundColor: c.accent, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}
                  >
                    <Text style={{ color: "#fffaf1", fontSize: 13 }}>Open & Edit Scrapbook Page</Text>
                  </Pressable>
                </View>
              ))
            )}
          </View>
        )}

        {/* Standalone Note Modal with Discard Protection */}
        <Modal
          visible={noteFormOpen}
          transparent
          animationType="fade"
          onRequestClose={() => {
            if (noteBody.trim() && noteBody !== (editingNote?.content || "")) setDiscardModal(true);
            else setNoteFormOpen(false);
          }}
        >
          <View style={{ flex: 1, backgroundColor: "#00000080", justifyContent: "center", padding: 18 }}>
            <View style={{ backgroundColor: c.paper, borderRadius: 14, padding: 18, gap: 10, maxWidth: 520, width: "100%", alignSelf: "center" }}>
              <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>
                {editingNote ? "Edit Personal Note" : "New Personal Note"}
              </Text>
              <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 6 }}>
                {NOTE_CATEGORIES.map((cat) => (
                  <Pressable
                    key={cat}
                    onPress={() => setNoteCategory(cat)}
                    style={{
                      paddingHorizontal: 10,
                      paddingVertical: 6,
                      borderRadius: 14,
                      backgroundColor: noteCategory === cat ? c.accent : c.well,
                    }}
                  >
                    <Text style={{ color: noteCategory === cat ? "#fff" : c.ink, fontSize: 11 }}>
                      {cat.replaceAll("_", " ")}
                    </Text>
                  </Pressable>
                ))}
              </ScrollView>
              <TextInput
                value={noteTitle}
                onChangeText={setNoteTitle}
                placeholder="Note title"
                placeholderTextColor={c.meta}
                style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 8, padding: 10, color: c.ink }}
              />
              <TextInput
                value={noteChapter}
                onChangeText={setNoteChapter}
                placeholder="Chapter association (optional)"
                placeholderTextColor={c.meta}
                style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 8, padding: 10, color: c.ink }}
              />
              <TextInput
                multiline
                value={noteBody}
                onChangeText={setNoteBody}
                placeholder="Your unedited personal thoughts…"
                placeholderTextColor={c.meta}
                style={{ minHeight: 120, backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 8, padding: 10, color: c.ink }}
              />
              <View style={{ flexDirection: "row", gap: 8 }}>
                <Pressable onPress={() => void saveStandaloneNote()} style={{ backgroundColor: c.accent, paddingHorizontal: 15, paddingVertical: 10, borderRadius: 8 }}>
                  <Text style={{ color: "#fffaf1", fontWeight: "600" }}>Save Note</Text>
                </Pressable>
                <Pressable
                  onPress={() => {
                    if (noteBody.trim() && noteBody !== (editingNote?.content || "")) setDiscardModal(true);
                    else setNoteFormOpen(false);
                  }}
                  style={{ backgroundColor: c.well, paddingHorizontal: 15, paddingVertical: 10, borderRadius: 8 }}
                >
                  <Text style={{ color: c.ink }}>Cancel</Text>
                </Pressable>
              </View>
            </View>
          </View>
        </Modal>

        {/* Discard Draft Confirmation */}
        <Modal visible={discardModal} transparent animationType="fade" onRequestClose={() => setDiscardModal(false)}>
          <View style={{ flex: 1, backgroundColor: "#00000088", justifyContent: "center", padding: 20 }}>
            <View style={{ backgroundColor: c.paper, borderRadius: 12, padding: 18, maxWidth: 380, alignSelf: "center", gap: 10 }}>
              <Text style={{ fontFamily: "Title", fontSize: 20, color: c.ink }}>Discard unsaved note?</Text>
              <View style={{ flexDirection: "row", gap: 8 }}>
                <Pressable onPress={() => setDiscardModal(false)} style={{ backgroundColor: c.accent, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 7 }}>
                  <Text style={{ color: "#fff" }}>Keep Editing</Text>
                </Pressable>
                <Pressable
                  onPress={() => {
                    setDiscardModal(false);
                    setNoteFormOpen(false);
                    setNoteBody("");
                  }}
                  style={{ backgroundColor: c.well, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 7 }}
                >
                  <Text style={{ color: c.ink }}>Discard</Text>
                </Pressable>
              </View>
            </View>
          </View>
        </Modal>

        {/* Manual Bookmark Modal */}
        <Modal visible={bmFormOpen} transparent animationType="fade" onRequestClose={() => setBmFormOpen(false)}>
          <View style={{ flex: 1, backgroundColor: "#00000080", justifyContent: "center", padding: 18 }}>
            <View style={{ backgroundColor: c.paper, borderRadius: 12, padding: 18, maxWidth: 420, width: "100%", alignSelf: "center", gap: 10 }}>
              <Text style={{ fontFamily: "Title", fontSize: 20, color: c.ink }}>Add Bookmark</Text>
              <TextInput value={bmLabel} onChangeText={setBmLabel} placeholder="Label (e.g. Chapter 12 turning point)" placeholderTextColor={c.meta} style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 8, padding: 10, color: c.ink }} />
              <TextInput value={bmPage} onChangeText={setBmPage} keyboardType="numeric" placeholder="Page number" placeholderTextColor={c.meta} style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 8, padding: 10, color: c.ink }} />
              <View style={{ flexDirection: "row", gap: 8 }}>
                <Pressable onPress={() => void createManualBookmark()} style={{ backgroundColor: c.accent, paddingHorizontal: 14, paddingVertical: 9, borderRadius: 8 }}>
                  <Text style={{ color: "#fff" }}>Save Bookmark</Text>
                </Pressable>
                <Pressable onPress={() => setBmFormOpen(false)} style={{ backgroundColor: c.well, paddingHorizontal: 14, paddingVertical: 9, borderRadius: 8 }}>
                  <Text style={{ color: c.ink }}>Cancel</Text>
                </Pressable>
              </View>
            </View>
          </View>
        </Modal>

        {/* Edit Highlight Modal */}
        <Modal visible={!!editingHighlight} transparent animationType="fade" onRequestClose={() => setEditingHighlight(null)}>
          <View style={{ flex: 1, backgroundColor: "#00000080", justifyContent: "center", padding: 18 }}>
            {editingHighlight && (
              <View style={{ backgroundColor: c.paper, borderRadius: 12, padding: 18, maxWidth: 460, width: "100%", alignSelf: "center", gap: 10 }}>
                <Text style={{ fontFamily: "Title", fontSize: 20, color: c.ink }}>Edit Highlight</Text>
                <TextInput multiline value={hlNoteDraft} onChangeText={setHlNoteDraft} placeholder="Annotation note…" placeholderTextColor={c.meta} style={{ minHeight: 80, backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 8, padding: 10, color: c.ink }} />
                <View style={{ flexDirection: "row", gap: 6, flexWrap: "wrap" }}>
                  {(Object.keys(HIGHLIGHT_SWATCHES) as HighlightColorKey[]).map((key) => (
                    <Pressable
                      key={key}
                      onPress={() => void saveHighlightEdit(key)}
                      style={{ paddingHorizontal: 10, paddingVertical: 7, borderRadius: 14, backgroundColor: HIGHLIGHT_SWATCHES[key].hex }}
                    >
                      <Text style={{ color: "#241812", fontSize: 12 }}>{HIGHLIGHT_SWATCHES[key].name}</Text>
                    </Pressable>
                  ))}
                </View>
                <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
                  <Pressable onPress={() => void saveHighlightEdit(undefined, !editingHighlight.is_favorite_quote)} style={{ backgroundColor: c.brass, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}>
                    <Text style={{ color: "#241812", fontSize: 12, fontWeight: "600" }}>
                      {editingHighlight.is_favorite_quote ? "Unmark Favourite Quote" : "Save as Favourite Quote"}
                    </Text>
                  </Pressable>
                  <Pressable onPress={() => void saveHighlightEdit()} style={{ backgroundColor: c.accent, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}>
                    <Text style={{ color: "#fff", fontSize: 12 }}>Save Note</Text>
                  </Pressable>
                  <Pressable onPress={() => setEditingHighlight(null)} style={{ backgroundColor: c.well, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}>
                    <Text style={{ color: c.ink, fontSize: 12 }}>Cancel</Text>
                  </Pressable>
                </View>
              </View>
            )}
          </View>
        </Modal>

        <AiAssistantSheet
          visible={aiOpen}
          dark={dark}
          token={token}
          bookId={selectedBook.id}
          bookTitle={selectedBook.title}
          bookFileId={bookFiles[0]?.id}
          boundaryChapter={999}
          boundaryPage={selectedBook.currentPage || 999}
          consentGranted={prefs.aiConsentGranted}
          onGrantConsent={() => onUpdatePrefs({ ...prefs, aiConsentGranted: true })}
          onClose={() => setAiOpen(false)}
          onSavedNote={() => loadBookJournal(selectedBook.id)}
        />
      </View>
    );
  }

  // ==================== MAIN JOURNAL SCREEN ====================
  return (
    <View style={{ gap: 14 }}>
      <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 10 }}>
        <View>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            SCREEN 28 · CENTRALIZED PERSONAL READING JOURNAL
          </Text>
          <Text style={{ fontFamily: "Title", fontSize: 30, color: c.ink }}>
            My Reading Journal
          </Text>
        </View>
        <View style={{ flexDirection: "row", gap: 8 }}>
          <Pressable
            onPress={() => setViewMode(viewMode === "grid" ? "list" : "grid")}
            style={{ backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, paddingHorizontal: 12, paddingVertical: 9, borderRadius: 8 }}
          >
            <Text style={{ color: c.ink, fontSize: 13 }}>
              {viewMode === "grid" ? "List View" : "Cover Grid"}
            </Text>
          </Pressable>
        </View>
      </View>

      {/* Dedicated Completed Book Review Pages Collection Card */}
      <Pressable
        accessibilityRole="button"
        onPress={onOpenReviewCollection}
        style={{
          ...cardStyle,
          backgroundColor: c.well,
          borderColor: c.brass,
          flexDirection: wide ? "row" : "column",
          justifyContent: "space-between",
          alignItems: wide ? "center" : "stretch",
        }}
      >
        <View style={{ gap: 3, flex: 1 }}>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.brass }}>
            ILLUSTRATED SCRAPBOOK GALLERY
          </Text>
          <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>
            Completed Book Review Pages
          </Text>
          <Text style={{ fontFamily: "Body", fontSize: 13, color: c.body }}>
            Browse, edit, export & print your personalized AI-illustrated reading-memory pages.
          </Text>
        </View>
        <View style={{ backgroundColor: c.accent, paddingHorizontal: 14, paddingVertical: 10, borderRadius: 9, alignSelf: wide ? "center" : "flex-start" }}>
          <Text style={{ color: "#fffaf1", fontWeight: "600", fontSize: 13 }}>Open Gallery ▸</Text>
        </View>
      </Pressable>

      <TextInput
        value={search}
        onChangeText={setSearch}
        placeholder="Search books by title, author, or series…"
        placeholderTextColor={c.meta}
        style={{ backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, borderRadius: 9, padding: 11, color: c.ink }}
      />

      <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 6 }}>
        {(["All", "CURRENTLY_READING", "COMPLETED", "TO_READ", "DNF"] as const).map((st) => (
          <Pressable
            key={st}
            onPress={() => setStatusFilter(st)}
            style={{
              paddingHorizontal: 10,
              paddingVertical: 7,
              borderRadius: 14,
              backgroundColor: statusFilter === st ? c.accent : c.paper,
              borderWidth: 1,
              borderColor: statusFilter === st ? c.accent : c.line,
            }}
          >
            <Text style={{ color: statusFilter === st ? "#fffaf1" : c.ink, fontSize: 12 }}>
              {st === "All" ? "All Statuses" : statuses[st as Status]}
            </Text>
          </Pressable>
        ))}
      </ScrollView>

      <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 6 }}>
        {["All", "Bookmarks", "Highlights", "Annotations", "Voice Notes", "Notes", "Reviews"].map((tf) => (
          <Pressable
            key={tf}
            onPress={() => setTypeFilter(tf)}
            style={{
              paddingHorizontal: 10,
              paddingVertical: 6,
              borderRadius: 14,
              backgroundColor: typeFilter === tf ? c.wood : c.well,
            }}
          >
            <Text style={{ color: typeFilter === tf ? "#fffaf1" : c.ink, fontSize: 12 }}>{tf}</Text>
          </Pressable>
        ))}
      </ScrollView>

      <View style={{ flexDirection: "row", gap: 6, flexWrap: "wrap", alignItems: "center" }}>
        <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>SORT:</Text>
        {(
          [
            ["recent", "Recently Updated"],
            ["title", "Title"],
            ["author", "Author"],
            ["series", "Series"],
            ["completed", "Completion Date"],
          ] as const
        ).map(([k, lbl]) => (
          <Pressable
            key={k}
            onPress={() => setSortBy(k)}
            style={{
              paddingHorizontal: 9,
              paddingVertical: 5,
              borderRadius: 7,
              backgroundColor: sortBy === k ? c.brass : c.well,
            }}
          >
            <Text style={{ color: sortBy === k ? "#241812" : c.ink, fontSize: 12 }}>{lbl}</Text>
          </Pressable>
        ))}
      </View>

      {!!notice && <Text style={{ color: c.meta, fontSize: 13 }}>{notice}</Text>}
      {loading && <ActivityIndicator color={c.brass} />}

      {!filteredBooks.length ? (
        <View style={cardStyle}>
          <Text style={{ color: c.meta, fontSize: 14 }}>No matching books found in your Journal.</Text>
        </View>
      ) : viewMode === "grid" ? (
        <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 12 }}>
          {filteredBooks.map((b) => {
            const cnt = counts[b.id];
            const totalEntries =
              (cnt?.bookmarks_count || 0) +
              (cnt?.highlights_count || 0) +
              (cnt?.annotations_count || 0) +
              (cnt?.voice_notes_count || 0) +
              (cnt?.notes_count || 0) +
              (cnt?.reviews_count || 0);
            return (
              <Pressable
                key={b.id}
                accessibilityRole="button"
                accessibilityLabel={`Open Journal for ${b.title}`}
                onPress={() => onSelectBook(b)}
                style={{
                  ...cardStyle,
                  width: wide ? 245 : Math.max(150, Math.floor((width - 48) / 2)),
                  alignItems: "center",
                  padding: 12,
                }}
              >
                <Jacket book={b} token={token} width={96} />
                <Text numberOfLines={2} style={{ fontFamily: "Title", fontSize: 17, color: c.ink, textAlign: "center" }}>
                  {b.title}
                </Text>
                <Text numberOfLines={1} style={{ fontFamily: "Body", fontSize: 12, color: c.meta, textAlign: "center" }}>
                  {b.author}
                </Text>
                <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta, textAlign: "center" }}>
                  {statuses[b.readingStatus]} · {totalEntries} entries
                </Text>
              </Pressable>
            );
          })}
        </View>
      ) : (
        <View style={{ gap: 10 }}>
          {filteredBooks.map((b) => {
            const cnt = counts[b.id];
            return (
              <Pressable
                key={b.id}
                onPress={() => onSelectBook(b)}
                style={{ ...cardStyle, flexDirection: "row", alignItems: "center", gap: 12 }}
              >
                <Jacket book={b} token={token} width={52} />
                <View style={{ flex: 1, gap: 3 }}>
                  <Text style={{ fontFamily: "Title", fontSize: 19, color: c.ink }}>{b.title}</Text>
                  <Text style={{ fontFamily: "Body", fontSize: 13, color: c.body }}>{b.author}</Text>
                  <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
                    {statuses[b.readingStatus]} · 🔖{cnt?.bookmarks_count || 0} · 🖍{cnt?.highlights_count || 0} · ✎{cnt?.annotations_count || 0} · 🎙{cnt?.voice_notes_count || 0} · 📝{cnt?.notes_count || 0} · ✦{cnt?.reviews_count || 0}
                  </Text>
                </View>
              </Pressable>
            );
          })}
        </View>
      )}
    </View>
  );
}
