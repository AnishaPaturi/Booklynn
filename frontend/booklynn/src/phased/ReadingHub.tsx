import React, { useCallback, useEffect, useState } from "react";
import {
  ActivityIndicator,
  Modal,
  Pressable,
  ScrollView,
  Text,
  View,
  useWindowDimensions,
} from "react-native";
import { api, OfflineError } from "../api";
import { palette, type Answers } from "../model";
import { Jacket } from "../library/Volume";
import {
  dateKey,
  duration,
  progress,
  statuses,
  streak,
  type Book,
  type Day,
  type Status,
} from "../library/model";
import type { Attachment } from "../library/Reader";
import {
  getSyncQueue,
  listOfflineEbooks,
  removeOfflineEbook,
  saveOfflineEbook,
  type OfflineEbookRecord,
} from "./offline";
import type {
  BookmarkEntry,
  EbookManifest,
  HighlightEntry,
  BookNoteEntry,
  ReaderMode,
  ReadingLocationAnchor,
} from "./types";

type JournalSummaryResponse = {
  bookCounts: {
    book_id: string;
    bookmarks_count: number;
    highlights_count: number;
    annotations_count: number;
    voice_notes_count: number;
    notes_count: number;
    reviews_count: number;
    last_journal_at: string;
  }[];
  recentBookmarks: (BookmarkEntry & { book_title: string })[];
  recentHighlights: (HighlightEntry & { book_title: string })[];
  recentNotes: (BookNoteEntry & { book_title: string })[];
  readingPositions: {
    book_id: string;
    book_file_id?: string | null;
    location_type: string;
    location_value: string;
    page_number?: number | null;
    total_pages?: number | null;
    progress_percentage?: number | null;
    chapter_title?: string | null;
    chapter_index?: number | null;
    updated_at: string;
  }[];
};

type Props = {
  token: string;
  userId: string;
  dark: boolean;
  a: Answers;
  books: Book[];
  activity: Day[];
  onOpenDetails: (book: Book) => void;
  onOpenReader: (
    book: Book,
    file?: Attachment,
    mode?: ReaderMode,
    anchor?: ReadingLocationAnchor,
  ) => void;
  onOpenBookJournal: (book: Book) => void;
  onOpenJournalHome: () => void;
  onOpenSessions: (book?: Book) => void;
  onOpenCustomize: () => void;
  onOpenImport: (targetBook?: Book) => void;
  onOpenFiles: (book: Book) => void;
  onUpdateProgress: (book: Book) => void;
  onChangeStatus: (book: Book, status: Status) => void;
};

export function ReadingHub({
  token,
  userId,
  dark,
  a,
  books,
  activity,
  onOpenDetails,
  onOpenReader,
  onOpenBookJournal,
  onOpenJournalHome,
  onOpenSessions,
  onOpenCustomize,
  onOpenImport,
  onOpenFiles,
  onUpdateProgress,
  onChangeStatus,
}: Props) {
  const c = palette(dark);
  const { width } = useWindowDimensions();
  const wide = width >= 860;

  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [offlineMode, setOfflineMode] = useState(false);
  const [summary, setSummary] = useState<JournalSummaryResponse>();
  const [offlineBooks, setOfflineBooks] = useState<OfflineEbookRecord[]>([]);
  const [pendingSyncCount, setPendingSyncCount] = useState(0);
  const [bookFilesMap, setBookFilesMap] = useState<Record<string, Attachment[]>>({});
  const [contextBook, setContextBook] = useState<Book>();
  const [busyBookId, setBusyBookId] = useState("");
  const [notice, setNotice] = useState("");

  const loadHub = useCallback(async () => {
    setLoading(true);
    setError("");
    try {
      const [offlineList, queue] = await Promise.all([
        listOfflineEbooks(userId),
        getSyncQueue(userId),
      ]);
      setOfflineBooks(offlineList);
      setPendingSyncCount(queue.length);

      const jSummary = await api<JournalSummaryResponse>("/journal", token);
      setSummary(jSummary);
      setOfflineMode(false);

      // Prefetch file lists for active & recently positioned books
      const activeIds = new Set<string>();
      books
        .filter((b) => b.readingStatus === "CURRENTLY_READING")
        .slice(0, 12)
        .forEach((b) => activeIds.add(b.id));
      jSummary.readingPositions.slice(0, 10).forEach((p) => activeIds.add(p.book_id));

      const filesEntries: Record<string, Attachment[]> = {};
      await Promise.all(
        [...activeIds].map(async (bid) => {
          try {
            const list = await api<Attachment[]>(`/books/${bid}/files`, token);
            filesEntries[bid] = list;
          } catch {}
        }),
      );
      setBookFilesMap(filesEntries);
    } catch (e) {
      if (e instanceof OfflineError) {
        setOfflineMode(true);
      } else {
        setError(e instanceof Error ? e.message : "Could not load Reading Hub.");
      }
    } finally {
      setLoading(false);
    }
  }, [books, token, userId]);

  useEffect(() => {
    void loadHub();
  }, [loadHub]);

  function getEbookFiles(bookId: string): Attachment[] {
    const serverFiles = (bookFilesMap[bookId] || []).filter((f) =>
      ["EPUB", "PDF", "TXT"].includes(f.fileFormat.toUpperCase()),
    );
    if (serverFiles.length) return serverFiles;
    const cached = offlineBooks.filter((o) => o.bookId === bookId);
    return cached.map((o) => ({
      id: o.fileId,
      fileFormat: o.format,
      fileName: o.fileName,
      fileSizeBytes: o.byteSize,
    }));
  }

  async function downloadForOffline(b: Book) {
    setBusyBookId(b.id);
    setNotice("");
    try {
      const files =
        bookFilesMap[b.id] ||
        (await api<Attachment[]>(`/books/${b.id}/files`, token));
      const ebook = files.find((f) =>
        ["EPUB", "PDF", "TXT"].includes(f.fileFormat.toUpperCase()),
      );
      if (!ebook) {
        onOpenImport(b);
        return;
      }
      const manifest = await api<EbookManifest>(
        `/books/${b.id}/files/${ebook.id}/document?includeContent=true`,
        token,
      );
      if (manifest.drmProtected || manifest.passwordRequired) {
        setNotice(manifest.notice || "Cannot cache encrypted file offline.");
        return;
      }
      await saveOfflineEbook({
        key: `${userId}:${b.id}:${ebook.id}`,
        userId,
        bookId: b.id,
        fileId: ebook.id,
        fileName: ebook.fileName,
        format: ebook.fileFormat.toUpperCase() as "EPUB" | "PDF" | "TXT",
        byteSize: ebook.fileSizeBytes,
        downloadedAt: new Date().toISOString(),
        manifest,
      });
      setOfflineBooks(await listOfflineEbooks(userId));
      setNotice(`Saved "${b.title}" for offline reading.`);
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Offline download failed.");
    } finally {
      setBusyBookId("");
    }
  }

  async function removeOfflineCopy(b: Book) {
    const matches = offlineBooks.filter((o) => o.bookId === b.id);
    for (const m of matches) {
      await removeOfflineEbook(userId, b.id, m.fileId);
    }
    setOfflineBooks(await listOfflineEbooks(userId));
    setNotice(`Removed offline copy of "${b.title}". Your Journal entries remain preserved.`);
  }

  function launchBook(b: Book, mode?: ReaderMode, anchor?: ReadingLocationAnchor) {
    const files = getEbookFiles(b.id);
    if (files.length > 0) {
      onOpenReader(b, files[0], mode, anchor);
      return;
    }
    // No attached ebook file: offer import, restore, or manual physical tracking
    setContextBook(b);
  }

  const posMap = new Map(
    (summary?.readingPositions || []).map((p) => [p.book_id, p]),
  );
  const currentlyReading = books.filter(
    (b) => b.readingStatus === "CURRENTLY_READING",
  );
  const recentlyOpened = [...books]
    .filter((b) => posMap.has(b.id))
    .sort((x, y) =>
      (posMap.get(y.id)?.updated_at || "").localeCompare(
        posMap.get(x.id)?.updated_at || "",
      ),
    );
  const continueBook = recentlyOpened[0] || currentlyReading[0];
  const readingQueue = books.filter((b) => b.readingStatus === "TO_READ");
  const downloadedBookRecords = books.filter((b) =>
    offlineBooks.some((o) => o.bookId === b.id),
  );

  const today = activity.find((d) => d.day === dateKey());
  const currentStreak = streak(activity);
  const weeklyGoalDays = Number(a.week || 3);
  const weekCutoff = new Date(Date.now() - 6 * 86400000).toISOString().slice(0, 10);
  const activeDaysThisWeek = activity.filter(
    (d) =>
      d.day >= weekCutoff &&
      (d.reading_seconds > 0 || d.pages_read > 0 || d.epub_locations > 0),
  ).length;

  const sectionStyle = {
    backgroundColor: c.paper,
    borderRadius: 12,
    borderWidth: 1,
    borderColor: c.line,
    padding: 15,
    gap: 10,
  };

  function renderBookCard(b: Book, compact = false) {
    const pos = posMap.get(b.id);
    const hasEbook = getEbookFiles(b.id).length > 0;
    const isOffline = offlineBooks.some((o) => o.bookId === b.id);
    const pct =
      pos?.progress_percentage != null
        ? Math.round(Number(pos.progress_percentage))
        : progress(b);
    const chapterText =
      pos?.chapter_title ||
      (b.details.chapter ? `Chapter ${b.details.chapter}` : "");
    const pageText =
      pos?.page_number && pos?.total_pages
        ? `Page ${pos.page_number} of ${pos.total_pages}`
        : b.totalPages
          ? `Page ${b.currentPage || 0} of ${b.totalPages}`
          : "";

    return (
      <Pressable
        key={b.id}
        accessibilityRole="button"
        accessibilityLabel={`${b.title} by ${b.author}`}
        onPress={() => onOpenDetails(b)}
        onLongPress={() => setContextBook(b)}
        style={{
          ...sectionStyle,
          width: compact ? Math.min(width - 64, 305) : "100%",
          padding: 13,
        }}
      >
        <View style={{ flexDirection: "row", gap: 12, alignItems: "center" }}>
          <Jacket book={b} token={token} width={60} />
          <View style={{ flex: 1, gap: 3 }}>
            <Text numberOfLines={2} style={{ fontFamily: "Title", fontSize: 19, color: c.ink }}>
              {b.title}
            </Text>
            <Text numberOfLines={1} style={{ fontFamily: "Body", fontSize: 13, color: c.body }}>
              {b.author}
            </Text>
            {!!chapterText && (
              <Text numberOfLines={1} style={{ fontFamily: "Body", fontSize: 12, color: c.meta }}>
                {chapterText}
              </Text>
            )}
            <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
              {pct}%{pageText ? ` · ${pageText}` : ""}
              {isOffline ? " · Offline ready" : ""}
              {!hasEbook ? " · Physical / No file" : ""}
            </Text>
            <View style={{ height: 5, borderRadius: 4, backgroundColor: c.line, marginTop: 2 }}>
              <View style={{ width: `${Math.min(100, pct)}%`, height: 5, borderRadius: 4, backgroundColor: c.green }} />
            </View>
          </View>
        </View>
        <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
          <Pressable
            accessibilityRole="button"
            onPress={() => launchBook(b)}
            style={{
              backgroundColor: hasEbook ? c.accent : c.well,
              borderWidth: 1,
              borderColor: hasEbook ? c.accent : c.line,
              paddingHorizontal: 12,
              paddingVertical: 8,
              borderRadius: 8,
            }}
          >
            <Text style={{ color: hasEbook ? "#fffaf1" : c.ink, fontFamily: "Body", fontSize: 13 }}>
              {hasEbook ? "Resume" : "Track / Attach"}
            </Text>
          </Pressable>
          <Pressable
            accessibilityRole="button"
            onPress={() => onOpenBookJournal(b)}
            style={{
              backgroundColor: c.well,
              borderWidth: 1,
              borderColor: c.line,
              paddingHorizontal: 11,
              paddingVertical: 8,
              borderRadius: 8,
            }}
          >
            <Text style={{ color: c.body, fontFamily: "Body", fontSize: 13 }}>Journal</Text>
          </Pressable>
          <Pressable
            accessibilityRole="button"
            onPress={() => setContextBook(b)}
            style={{
              paddingHorizontal: 9,
              paddingVertical: 8,
              borderRadius: 8,
            }}
          >
            <Text style={{ color: c.meta, fontFamily: "Mono", fontSize: 13 }}>•••</Text>
          </Pressable>
        </View>
      </Pressable>
    );
  }

  return (
    <View style={{ gap: 16 }}>
      {/* Header Actions */}
      <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 10 }}>
        <View>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            SCREEN 25 · READING SANCTUARY HUB
          </Text>
          <Text style={{ fontFamily: "Title", fontSize: 30, color: c.ink }}>
            Reading Hub
          </Text>
        </View>
        <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
          <Pressable
            accessibilityRole="button"
            onPress={() => onOpenImport()}
            style={{ backgroundColor: c.accent, paddingHorizontal: 13, paddingVertical: 10, borderRadius: 9 }}
          >
            <Text style={{ color: "#fffaf1", fontFamily: "Body", fontSize: 13 }}>+ Import Ebook</Text>
          </Pressable>
          <Pressable
            accessibilityRole="button"
            onPress={onOpenJournalHome}
            style={{ backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, paddingHorizontal: 13, paddingVertical: 10, borderRadius: 9 }}
          >
            <Text style={{ color: c.ink, fontFamily: "Body", fontSize: 13 }}>My Journal</Text>
          </Pressable>
          <Pressable
            accessibilityRole="button"
            onPress={onOpenCustomize}
            style={{ backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, paddingHorizontal: 13, paddingVertical: 10, borderRadius: 9 }}
          >
            <Text style={{ color: c.ink, fontFamily: "Body", fontSize: 13 }}>Customize Reader</Text>
          </Pressable>
        </View>
      </View>

      {offlineMode && (
        <View style={{ padding: 12, backgroundColor: c.well, borderRadius: 9, borderWidth: 1, borderColor: c.brass }}>
          <Text style={{ color: c.ink, fontFamily: "Body", fontSize: 13 }}>
            Offline mode — showing cached library & downloaded ebooks.{pendingSyncCount > 0 ? ` ${pendingSyncCount} change(s) queued to sync.` : ""}
          </Text>
        </View>
      )}

      {!!notice && (
        <Pressable onPress={() => setNotice("")} style={{ padding: 11, backgroundColor: c.well, borderRadius: 8, borderWidth: 1, borderColor: c.brass }}>
          <Text style={{ color: c.ink, fontFamily: "Body", fontSize: 13 }}>{notice}</Text>
        </Pressable>
      )}

      {!!error && (
        <View style={{ ...sectionStyle, borderColor: c.accent }}>
          <Text style={{ color: c.accent, fontFamily: "Body" }}>{error}</Text>
          <Pressable
            onPress={() => void loadHub()}
            style={{ alignSelf: "flex-start", backgroundColor: c.well, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}
          >
            <Text style={{ color: c.ink }}>Retry</Text>
          </Pressable>
        </View>
      )}

      {loading && <ActivityIndicator color={c.brass} />}

      {/* Activity, Weekly Goal & Streak Strip */}
      <Pressable
        accessibilityRole="button"
        onPress={() => onOpenSessions(continueBook)}
        style={{
          ...sectionStyle,
          backgroundColor: c.well,
          flexDirection: wide ? "row" : "column",
          justifyContent: "space-between",
          alignItems: wide ? "center" : "stretch",
        }}
      >
        <View style={{ gap: 3 }}>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            TODAY’S READING ACTIVITY · TAP FOR SESSIONS & FOCUS TIMER
          </Text>
          <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>
            {duration(today?.reading_seconds || 0)} · {today?.pages_read || 0} pages · {today?.epub_locations || 0} ebook locations
          </Text>
        </View>
        <View style={{ flexDirection: "row", gap: 16 }}>
          <View>
            <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>WEEKLY GOAL</Text>
            <Text style={{ fontFamily: "Title", fontSize: 19, color: c.green }}>
              {activeDaysThisWeek} / {weeklyGoalDays} days
            </Text>
          </View>
          <View>
            <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>STREAK</Text>
            <Text style={{ fontFamily: "Title", fontSize: 19, color: c.brass }}>
              {currentStreak} day{currentStreak === 1 ? "" : "s"}
            </Text>
          </View>
        </View>
      </Pressable>

      {/* Continue Reading Hero */}
      {continueBook ? (
        <View style={{ ...sectionStyle, borderColor: c.brass, backgroundColor: c.paper }}>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.brass }}>CONTINUE READING</Text>
          <View style={{ flexDirection: wide ? "row" : "column", gap: 14, alignItems: wide ? "center" : "stretch" }}>
            <Pressable onPress={() => onOpenDetails(continueBook)} style={{ flexDirection: "row", gap: 14, flex: 1, alignItems: "center" }}>
              <Jacket book={continueBook} token={token} width={78} />
              <View style={{ flex: 1, gap: 4 }}>
                <Text style={{ fontFamily: "Title", fontSize: 24, color: c.ink }}>{continueBook.title}</Text>
                <Text style={{ fontFamily: "Body", fontSize: 14, color: c.body }}>{continueBook.author}</Text>
                <Text style={{ fontFamily: "Mono", fontSize: 12, color: c.meta }}>
                  {posMap.get(continueBook.id)?.chapter_title ||
                    (continueBook.details.chapter ? `Chapter ${continueBook.details.chapter}` : statuses[continueBook.readingStatus])}
                  {" · "}
                  {posMap.get(continueBook.id)?.progress_percentage != null
                    ? `${Math.round(Number(posMap.get(continueBook.id)?.progress_percentage))}%`
                    : `${progress(continueBook)}%`}
                </Text>
                <View style={{ height: 6, borderRadius: 4, backgroundColor: c.line, marginTop: 4 }}>
                  <View
                    style={{
                      width: `${Math.min(
                        100,
                        posMap.get(continueBook.id)?.progress_percentage != null
                          ? Math.round(Number(posMap.get(continueBook.id)?.progress_percentage))
                          : progress(continueBook),
                      )}%`,
                      height: 6,
                      borderRadius: 4,
                      backgroundColor: c.green,
                    }}
                  />
                </View>
              </View>
            </Pressable>
            <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
              <Pressable
                accessibilityRole="button"
                onPress={() => launchBook(continueBook, "conventional")}
                style={{ backgroundColor: c.accent, paddingHorizontal: 14, paddingVertical: 11, borderRadius: 9 }}
              >
                <Text style={{ color: "#fffaf1", fontWeight: "600", fontSize: 14 }}>Read (2D)</Text>
              </Pressable>
              <Pressable
                accessibilityRole="button"
                onPress={() => launchBook(continueBook, "immersive")}
                style={{ backgroundColor: c.wood, paddingHorizontal: 14, paddingVertical: 11, borderRadius: 9 }}
              >
                <Text style={{ color: "#fffaf1", fontWeight: "600", fontSize: 14 }}>Immersive 3D</Text>
              </Pressable>
              <Pressable
                accessibilityRole="button"
                onPress={() => onOpenBookJournal(continueBook)}
                style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, paddingHorizontal: 12, paddingVertical: 11, borderRadius: 9 }}
              >
                <Text style={{ color: c.ink, fontSize: 14 }}>Journal</Text>
              </Pressable>
            </View>
          </View>
        </View>
      ) : (
        <View style={sectionStyle}>
          <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>
            Ready for your next chapter
          </Text>
          <Text style={{ fontFamily: "Body", fontSize: 14, color: c.body }}>
            Import an EPUB, PDF, or TXT ebook—or start tracking a physical book from your library.
          </Text>
          <Pressable
            onPress={() => onOpenImport()}
            style={{ alignSelf: "flex-start", backgroundColor: c.accent, paddingHorizontal: 14, paddingVertical: 10, borderRadius: 9 }}
          >
            <Text style={{ color: "#fffaf1", fontSize: 14 }}>Import Ebook</Text>
          </Pressable>
        </View>
      )}

      {/* Currently Reading Carousel */}
      {currentlyReading.length > 0 && (
        <View style={{ gap: 8 }}>
          <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>
            Currently Reading ({currentlyReading.length})
          </Text>
          <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 12 }}>
            {currentlyReading.map((b) => renderBookCard(b, true))}
          </ScrollView>
        </View>
      )}

      {/* Recently Opened */}
      {recentlyOpened.length > 0 && (
        <View style={{ gap: 8 }}>
          <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>
            Recently Opened
          </Text>
          <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 12 }}>
            {recentlyOpened.slice(0, 8).map((b) => renderBookCard(b, true))}
          </ScrollView>
        </View>
      )}

      {/* Downloaded Books */}
      <View style={{ gap: 8 }}>
        <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>
          Downloaded for Offline Reading ({downloadedBookRecords.length})
        </Text>
        {downloadedBookRecords.length === 0 ? (
          <View style={sectionStyle}>
            <Text style={{ fontFamily: "Body", fontSize: 13, color: c.meta }}>
              Long-press any ebook card and select “Download for offline reading” to cache chapters for flights or offline sessions.
            </Text>
          </View>
        ) : (
          <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 12 }}>
            {downloadedBookRecords.map((b) => renderBookCard(b, true))}
          </ScrollView>
        )}
      </View>

      {/* Reading Queue (TBR) */}
      {readingQueue.length > 0 && (
        <View style={{ gap: 8 }}>
          <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>
            Reading Queue ({readingQueue.length})
          </Text>
          <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 12 }}>
            {readingQueue.slice(0, 10).map((b) => renderBookCard(b, true))}
          </ScrollView>
        </View>
      )}

      {/* Recent Bookmarks, Highlights & Journal Entries */}
      <View style={{ flexDirection: wide ? "row" : "column", gap: 12 }}>
        <View style={{ ...sectionStyle, flex: 1 }}>
          <Text style={{ fontFamily: "Title", fontSize: 19, color: c.ink }}>
            Recent Bookmarks
          </Text>
          {!summary?.recentBookmarks.length ? (
            <Text style={{ color: c.meta, fontSize: 13 }}>No bookmarks saved yet.</Text>
          ) : (
            summary.recentBookmarks.slice(0, 5).map((bm) => {
              const b = books.find((x) => x.id === bm.book_id);
              return (
                <Pressable
                  key={bm.id}
                  onPress={() => {
                    if (!b) return;
                    launchBook(b, "conventional", {
                      format: bm.location_type === "PDF_PAGE" ? "PDF" : "EPUB",
                      bookId: b.id,
                      bookFileId: bm.book_file_id || undefined,
                      chapterIndex: bm.chapter_index || 0,
                      chapterTitle: bm.chapter_title || undefined,
                      cfi: bm.location_type === "EPUB_CFI" ? bm.location_value : undefined,
                      pageNumber: bm.page_number || undefined,
                      progressPercentage: 0,
                    });
                  }}
                  style={{ padding: 9, backgroundColor: c.well, borderRadius: 8 }}
                >
                  <Text style={{ fontFamily: "Body", fontSize: 13, color: c.ink, fontWeight: "600" }}>
                    {bm.label || "Bookmark"} · {bm.book_title}
                  </Text>
                  <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
                    {bm.chapter_title || (bm.page_number ? `Page ${bm.page_number}` : bm.location_value)}
                  </Text>
                </Pressable>
              );
            })
          )}
        </View>

        <View style={{ ...sectionStyle, flex: 1 }}>
          <Text style={{ fontFamily: "Title", fontSize: 19, color: c.ink }}>
            Recent Highlights
          </Text>
          {!summary?.recentHighlights.length ? (
            <Text style={{ color: c.meta, fontSize: 13 }}>No highlights captured yet.</Text>
          ) : (
            summary.recentHighlights.slice(0, 5).map((h) => {
              const b = books.find((x) => x.id === h.book_id);
              return (
                <Pressable
                  key={h.id}
                  onPress={() => {
                    if (!b) return;
                    launchBook(b, "conventional", {
                      format: h.location_type === "PDF_PAGE" ? "PDF" : "EPUB",
                      bookId: b.id,
                      bookFileId: h.book_file_id || undefined,
                      chapterIndex: h.chapter_index || 0,
                      chapterTitle: h.chapter_title || undefined,
                      cfi: h.location_type === "EPUB_CFI" ? h.start_location : undefined,
                      pageNumber: h.page_number || undefined,
                      progressPercentage: 0,
                    });
                  }}
                  style={{ padding: 9, backgroundColor: c.well, borderRadius: 8 }}
                >
                  <Text numberOfLines={2} style={{ fontFamily: "Italic", fontSize: 13, color: c.ink }}>
                    “{h.selected_text}”
                  </Text>
                  <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
                    {h.book_title} · {h.color}
                  </Text>
                </Pressable>
              );
            })
          )}
        </View>

        <View style={{ ...sectionStyle, flex: 1 }}>
          <Text style={{ fontFamily: "Title", fontSize: 19, color: c.ink }}>
            Recent Journal Entries
          </Text>
          {!summary?.recentNotes.length ? (
            <Text style={{ color: c.meta, fontSize: 13 }}>No reading notes written yet.</Text>
          ) : (
            summary.recentNotes.slice(0, 5).map((n) => {
              const b = books.find((x) => x.id === n.book_id);
              return (
                <Pressable
                  key={n.id}
                  onPress={() => b && onOpenBookJournal(b)}
                  style={{ padding: 9, backgroundColor: c.well, borderRadius: 8 }}
                >
                  <Text style={{ fontFamily: "Body", fontSize: 13, color: c.ink, fontWeight: "600" }}>
                    {n.title} · {n.book_title}
                  </Text>
                  <Text numberOfLines={2} style={{ fontFamily: "Body", fontSize: 12, color: c.body }}>
                    {n.content}
                  </Text>
                </Pressable>
              );
            })
          )}
        </View>
      </View>

      {/* Long-Press Contextual Actions Modal */}
      <Modal
        visible={!!contextBook}
        transparent
        animationType="fade"
        onRequestClose={() => setContextBook(undefined)}
      >
        <Pressable
          onPress={() => setContextBook(undefined)}
          style={{ flex: 1, backgroundColor: "#00000080", justifyContent: "center", padding: 20 }}
        >
          {contextBook && (
            <Pressable
              onPress={(e) => e.stopPropagation()}
              style={{
                backgroundColor: c.paper,
                borderRadius: 14,
                borderWidth: 1,
                borderColor: c.line,
                maxWidth: 420,
                width: "100%",
                alignSelf: "center",
                padding: 18,
                gap: 8,
              }}
            >
              <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>
                {contextBook.title}
              </Text>
              <Text style={{ fontFamily: "Body", fontSize: 13, color: c.meta, marginBottom: 4 }}>
                {contextBook.author}
              </Text>
              {getEbookFiles(contextBook.id).length > 0 ? (
                <>
                  <Pressable
                    onPress={() => {
                      const b = contextBook;
                      setContextBook(undefined);
                      onOpenReader(b, getEbookFiles(b.id)[0], "conventional");
                    }}
                    style={{ padding: 11, backgroundColor: c.accent, borderRadius: 8 }}
                  >
                    <Text style={{ color: "#fffaf1", fontWeight: "600" }}>Resume reading (2D)</Text>
                  </Pressable>
                  <Pressable
                    onPress={() => {
                      const b = contextBook;
                      setContextBook(undefined);
                      onOpenReader(b, getEbookFiles(b.id)[0], "immersive");
                    }}
                    style={{ padding: 11, backgroundColor: c.wood, borderRadius: 8 }}
                  >
                    <Text style={{ color: "#fffaf1", fontWeight: "600" }}>Resume reading (Immersive 3D)</Text>
                  </Pressable>
                </>
              ) : (
                <View style={{ padding: 10, backgroundColor: c.well, borderRadius: 8, gap: 6 }}>
                  <Text style={{ color: c.body, fontSize: 13 }}>
                    No ebook file attached to this book yet.
                  </Text>
                  <Pressable
                    onPress={() => {
                      const b = contextBook;
                      setContextBook(undefined);
                      onOpenImport(b);
                    }}
                    style={{ padding: 9, backgroundColor: c.accent, borderRadius: 7 }}
                  >
                    <Text style={{ color: "#fffaf1", textAlign: "center" }}>Import / Restore Ebook File</Text>
                  </Pressable>
                  <Pressable
                    onPress={() => {
                      const b = contextBook;
                      setContextBook(undefined);
                      onOpenSessions(b);
                    }}
                    style={{ padding: 9, backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, borderRadius: 7 }}
                  >
                    <Text style={{ color: c.ink, textAlign: "center" }}>Log Physical Book Progress</Text>
                  </Pressable>
                </View>
              )}

              {[
                { label: "Open book details", fn: () => onOpenDetails(contextBook) },
                { label: "Open book journal", fn: () => onOpenBookJournal(contextBook) },
                offlineBooks.some((o) => o.bookId === contextBook.id)
                  ? { label: "Remove offline download", fn: () => void removeOfflineCopy(contextBook) }
                  : { label: busyBookId === contextBook.id ? "Downloading…" : "Download for offline reading", fn: () => void downloadForOffline(contextBook) },
                { label: "Manage attached ebook", fn: () => onOpenFiles(contextBook) },
                { label: "Update reading progress", fn: () => onUpdateProgress(contextBook) },
                { label: "Mark completed", fn: () => onChangeStatus(contextBook, "COMPLETED") },
                { label: "Move to TBR", fn: () => onChangeStatus(contextBook, "TO_READ") },
                { label: "Mark DNF", fn: () => onChangeStatus(contextBook, "DNF") },
              ].map((item) => (
                <Pressable
                  key={item.label}
                  onPress={() => {
                    setContextBook(undefined);
                    item.fn();
                  }}
                  style={{
                    paddingVertical: 10,
                    paddingHorizontal: 12,
                    backgroundColor: c.well,
                    borderRadius: 8,
                    borderWidth: 1,
                    borderColor: c.line,
                  }}
                >
                  <Text style={{ color: c.ink, fontFamily: "Body", fontSize: 14 }}>{item.label}</Text>
                </Pressable>
              ))}
            </Pressable>
          )}
        </Pressable>
      </Modal>
    </View>
  );
}
