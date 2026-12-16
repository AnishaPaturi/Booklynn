import React, { useCallback, useEffect, useMemo, useRef, useState } from "react";
import {
  ActivityIndicator,
  AppState,
  Image,
  Modal,
  PanResponder,
  Platform,
  Pressable,
  ScrollView,
  Text,
  TextInput,
  View,
  useWindowDimensions,
} from "react-native";
import * as Clipboard from "expo-clipboard";
import Slider from "@react-native-community/slider";
import { randomUUID } from "expo-crypto";
import { api, OfflineError } from "../api";
import { palette } from "../model";
import type { Book } from "../library/model";
import type { Attachment } from "../library/Reader";
import type { Figure } from "../library/rig";
import {
  HIGHLIGHT_SWATCHES,
  resolveFontFamily,
  resolvePaperColors,
} from "./defaults";
import {
  enqueueSyncMutation,
  getOfflineEbook,
  saveOfflineEbook,
} from "./offline";
import {
  buildEpubCfi,
  computeEbookProgressPercentage,
  findSliceForCharOffset,
  paginateChapter,
  parseEpubCfi,
} from "./readingMath";
import { ambientAudio } from "./ambientAudio";
import { ImmersiveBook3D } from "./ImmersiveBook3D";
import { AiAssistantSheet } from "./AiAssistantSheet";
import type {
  BookmarkEntry,
  EbookManifest,
  HighlightColorKey,
  HighlightEntry,
  PhaseENarrationBridge,
  ReaderMode,
  ReaderPreferences,
  ReadingLocationAnchor,
  VoiceNoteEntry,
} from "./types";

type SearchMatch = {
  chapterIndex: number;
  chapterTitle: string;
  pageNumber: number;
  locationValue: string;
  snippet: string;
  matchCount: number;
};

type Props = {
  book: Book;
  file: Attachment;
  token: string;
  userId: string;
  dark: boolean;
  reduceMotion: boolean;
  prefs: ReaderPreferences;
  phaseCFigure?: Figure;
  initialMode?: ReaderMode;
  initialAnchor?: ReadingLocationAnchor;
  onUpdatePrefs: (next: ReaderPreferences) => void;
  onExit: () => void;
  onOpenCustomize: () => void;
  onOpenJournal: (book: Book) => void;
  onOpenSessions: (book: Book) => void;
  onRequestComplete: (book: Book, page: number, totalPages: number) => void;
  onRegisterPhaseE?: (bridge: PhaseENarrationBridge | null) => void;
};

export function HybridReader({
  book,
  file,
  token,
  userId,
  dark,
  reduceMotion,
  prefs,
  phaseCFigure,
  initialMode,
  initialAnchor,
  onUpdatePrefs,
  onExit,
  onOpenCustomize,
  onOpenJournal,
  onOpenSessions,
  onRequestComplete,
  onRegisterPhaseE,
}: Props) {
  const c = palette(dark);
  const paper = resolvePaperColors(prefs);
  const { width, height } = useWindowDimensions();
  const isWide = width >= 820;

  const [mode, setMode] = useState<ReaderMode>(initialMode || prefs.preferredMode || "conventional");
  const [chromeVisible, setChromeVisible] = useState(true);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [manifest, setManifest] = useState<EbookManifest>();
  const [pdfPassword, setPdfPassword] = useState("");
  const [passwordInput, setPasswordInput] = useState("");
  const [passwordModal, setPasswordModal] = useState(false);

  // Reading location state
  const [chapterIndex, setChapterIndex] = useState(initialAnchor?.chapterIndex || 0);
  const [charOffset, setCharOffset] = useState(initialAnchor?.charOffset || 0);
  const [pdfPage, setPdfPage] = useState(initialAnchor?.pageNumber || 1);
  const [pdfImageUri, setPdfImageUri] = useState("");
  const [pdfPageText, setPdfPageText] = useState("");
  const [pdfHasTextLayer, setPdfHasTextLayer] = useState(true);
  const [pdfZoom, setPdfZoom] = useState(1);
  const [pdfPan, setPdfPan] = useState({ x: 0, y: 0 });
  const [showPdfTextSheet, setShowPdfTextSheet] = useState(false);

  // Navigation history for "Return to Previous Position"
  const [returnPosition, setReturnPosition] = useState<{
    chapterIndex: number;
    charOffset: number;
    pdfPage: number;
    label: string;
  } | null>(null);

  // Journal items synchronized with reader
  const [bookmarks, setBookmarks] = useState<BookmarkEntry[]>([]);
  const [highlights, setHighlights] = useState<HighlightEntry[]>([]);
  const [voiceNotes, setVoiceNotes] = useState<VoiceNoteEntry[]>([]);

  // Interactive sheets & modals
  const [tocOpen, setTocOpen] = useState(false);
  const [searchOpen, setSearchOpen] = useState(false);
  const [searchQuery, setSearchQuery] = useState("");
  const [searchBusy, setSearchBusy] = useState(false);
  const [searchMatches, setSearchMatches] = useState<SearchMatch[]>([]);
  const [searchNotice, setSearchNotice] = useState("");
  const [emphasizedTerm, setEmphasizedTerm] = useState("");
  const [selectionState, setSelectionState] = useState<{
    text: string;
    paragraphOffset: number;
    existingHighlight?: HighlightEntry;
  } | null>(null);
  const [annotationDraft, setAnnotationDraft] = useState("");
  const [annotationModalOpen, setAnnotationModalOpen] = useState(false);
  const [dictionaryResult, setDictionaryResult] = useState<{ word: string; definition: string } | null>(null);
  const [aiOpen, setAiOpen] = useState(false);
  const [aiSelectedPassage, setAiSelectedPassage] = useState<string>();
  const [finishPromptDismissed, setFinishPromptDismissed] = useState(false);
  const [notice, setNotice] = useState("");
  const [narrationSpan, setNarrationSpan] = useState<{
    chapterIndex: number;
    charStart: number;
    charEnd: number;
  } | null>(null);

  // Reading session tracking
  const sessionIdRef = useRef<string | null>(null);
  const lastActivityTsRef = useRef(Date.now());
  const sessionPagesRef = useRef(0);
  const lastPageVisitRef = useRef<string>("");
  const pdfBlobUrlRef = useRef<string>("");
  const lastTapTsRef = useRef(0);
  const pinchDistRef = useRef(0);

  const isPdf = file.fileFormat.toUpperCase() === "PDF";
  const effectiveLayout = useMemo(() => {
    if (isPdf) return "single";
    if (prefs.layoutMode === "scroll") return "scroll";
    if (prefs.layoutMode === "double") return isWide ? "double" : "single";
    if (prefs.layoutMode === "single") return "single";
    // Auto: double-page spread on wide tablets/desktops, single-page on portrait phones
    return isWide && mode === "conventional" ? "double" : "single";
  }, [isPdf, isWide, mode, prefs.layoutMode]);

  const currentChapter = manifest?.chapters[chapterIndex];
  const chapterSlices = useMemo(() => {
    if (!currentChapter) return [];
    const colWidth =
      effectiveLayout === "double"
        ? Math.min(440, Math.floor((width - 80) / 2))
        : Math.min(680, width - 32);
    const colHeight = Math.max(320, height - 210);
    return paginateChapter(
      currentChapter,
      prefs.fontSize,
      prefs.lineSpacing,
      colWidth,
      colHeight,
      prefs.pageMargins,
    );
  }, [
    currentChapter,
    effectiveLayout,
    width,
    height,
    prefs.fontSize,
    prefs.lineSpacing,
    prefs.pageMargins,
  ]);

  const sliceIndex = useMemo(
    () => findSliceForCharOffset(chapterSlices, charOffset),
    [chapterSlices, charOffset],
  );

  const progressPercentage = useMemo(() => {
    if (isPdf && manifest?.totalPages) {
      return Number(Math.min(100, (pdfPage / manifest.totalPages) * 100).toFixed(2));
    }
    if (manifest?.chapters.length) {
      return computeEbookProgressPercentage(manifest.chapters, chapterIndex, charOffset);
    }
    return 0;
  }, [isPdf, manifest, pdfPage, chapterIndex, charOffset]);

  const isAtFinalPage = useMemo(() => {
    if (!manifest) return false;
    if (isPdf) return manifest.totalPages > 0 && pdfPage >= manifest.totalPages;
    return (
      manifest.chapters.length > 0 &&
      chapterIndex >= manifest.chapters.length - 1 &&
      sliceIndex >= Math.max(0, chapterSlices.length - 1)
    );
  }, [manifest, isPdf, pdfPage, chapterIndex, sliceIndex, chapterSlices.length]);

  const loadJournalEntries = useCallback(async () => {
    try {
      const j = await api<{
        bookmarks: BookmarkEntry[];
        highlights: HighlightEntry[];
        voiceNotes: VoiceNoteEntry[];
      }>(`/journal/books/${book.id}`, token);
      setBookmarks(j.bookmarks || []);
      setHighlights(j.highlights || []);
      setVoiceNotes(j.voiceNotes || []);
    } catch {}
  }, [book.id, token]);

  const loadDocumentAndPosition = useCallback(
    async (pwd?: string) => {
      setLoading(true);
      setError("");
      try {
        let doc: EbookManifest | undefined;
        try {
          doc = await api<EbookManifest>(
            `/books/${book.id}/files/${file.id}/document?includeContent=true`,
            token,
            undefined,
            undefined,
            false,
            undefined,
            pwd ? { "X-Document-Password": pwd } : undefined,
          );
          if (!doc.drmProtected && !doc.passwordRequired && doc.format !== "PDF") {
            void saveOfflineEbook({
              key: `${userId}:${book.id}:${file.id}`,
              userId,
              bookId: book.id,
              fileId: file.id,
              fileName: file.fileName,
              format: doc.format,
              byteSize: file.fileSizeBytes,
              downloadedAt: new Date().toISOString(),
              manifest: doc,
            }).catch(() => {});
          }
        } catch (e) {
          if (e instanceof OfflineError) {
            const cached = await getOfflineEbook(userId, book.id, file.id);
            if (cached?.manifest) {
              doc = cached.manifest;
              setNotice("Reading from offline cache.");
            } else {
              throw e;
            }
          } else {
            throw e;
          }
        }

        if (!doc) throw Error("Could not load ebook.");
        setManifest(doc);
        if (doc.passwordRequired) {
          setPasswordModal(true);
          setLoading(false);
          return;
        }
        if (doc.drmProtected) {
          setError(doc.notice || "This file is DRM-protected.");
          setLoading(false);
          return;
        }

        // Restore reading position if no explicit anchor was provided
        if (!initialAnchor) {
          try {
            const savedPos = await api<{
              locationValue: string;
              pageNumber?: number;
            }>(`/books/${book.id}/files/${file.id}/reading-position`, token);
            if (doc.format === "PDF" && savedPos.pageNumber) {
              setPdfPage(Math.max(1, Math.min(doc.totalPages || 1, savedPos.pageNumber)));
            } else {
              const parsed = parseEpubCfi(savedPos.locationValue);
              if (parsed) {
                setChapterIndex(
                  Math.max(0, Math.min(doc.chapters.length - 1, parsed.chapterIndex)),
                );
                setCharOffset(parsed.charOffset);
              }
            }
          } catch {}
        }
      } catch (e) {
        setError(e instanceof Error ? e.message : "Failed to open ebook.");
      } finally {
        setLoading(false);
      }
    },
    [book.id, file.id, file.fileName, file.fileSizeBytes, initialAnchor, token, userId],
  );

  useEffect(() => {
    void loadDocumentAndPosition();
    void loadJournalEntries();
  }, [loadDocumentAndPosition, loadJournalEntries]);

  // Load PDF page image + text when pdfPage changes
  useEffect(() => {
    if (!isPdf || !manifest || manifest.passwordRequired || manifest.drmProtected) return;
    let live = true;
    const ctrl = new AbortController();
    const hdr = pdfPassword ? { "X-Document-Password": pdfPassword } : undefined;

    api<Blob>(
      `/books/${book.id}/files/${file.id}/pdf/page/${pdfPage}/render?dpi=${prefs.renderQuality === "high" ? 180 : 132}`,
      token,
      undefined,
      ctrl.signal,
      true,
      undefined,
      hdr,
    )
      .then((blob) => {
        if (!live) return;
        if (Platform.OS === "web") {
          if (pdfBlobUrlRef.current) URL.revokeObjectURL(pdfBlobUrlRef.current);
          const url = URL.createObjectURL(blob);
          pdfBlobUrlRef.current = url;
          setPdfImageUri(url);
        } else {
          const reader = new FileReader();
          reader.onload = () => {
            if (live && typeof reader.result === "string") setPdfImageUri(reader.result);
          };
          reader.readAsDataURL(blob);
        }
      })
      .catch(() => {});

    api<{ text: string; hasTextLayer: boolean }>(
      `/books/${book.id}/files/${file.id}/pdf/page/${pdfPage}/text`,
      token,
      undefined,
      ctrl.signal,
      false,
      undefined,
      hdr,
    )
      .then((res) => {
        if (!live) return;
        setPdfPageText(res.text || "");
        setPdfHasTextLayer(res.hasTextLayer);
      })
      .catch(() => {});

    return () => {
      live = false;
      ctrl.abort();
    };
  }, [isPdf, manifest, pdfPage, pdfPassword, prefs.renderQuality, book.id, file.id, token]);

  useEffect(() => {
    return () => {
      if (pdfBlobUrlRef.current) URL.revokeObjectURL(pdfBlobUrlRef.current);
    };
  }, []);

  // Save canonical position (debounced) + offline queue fallback
  const persistPosition = useCallback(
    async (chIdx: number, offset: number, pageNum: number, pct: number) => {
      if (!manifest || manifest.passwordRequired || manifest.drmProtected) return;
      const locType = isPdf ? "PDF_PAGE" : manifest.format === "TXT" ? "TXT_OFFSET" : "EPUB_CFI";
      const locVal = isPdf ? `page=${pageNum}` : buildEpubCfi(chIdx, offset);
      const total = isPdf ? manifest.totalPages : manifest.totalPages || 1;
      const body = {
        locationType: locType,
        locationValue: locVal,
        pageNumber: isPdf ? pageNum : Math.max(1, Math.round((pct / 100) * total)),
        totalPages: Math.max(1, total),
        progressPercentage: pct,
      };
      try {
        await api(`/books/${book.id}/files/${file.id}/reading-position`, token, body, undefined, false, "PUT");
        await api(
          `/reading-progress/${file.id}`,
          token,
          {
            format: manifest.format,
            currentPage: body.pageNumber,
            totalPages: body.totalPages,
            chapterHref: manifest.chapters[chIdx]?.href || null,
            epubCfi: isPdf ? null : locVal,
            progressPercentage: pct,
            positionData: JSON.stringify({
              booklynnPhaseD: 1,
              chapterIndex: chIdx,
              charOffset: offset,
              pageNumber: pageNum,
            }),
          },
          undefined,
          false,
          "PUT",
        );
      } catch (e) {
        if (e instanceof OfflineError) {
          await enqueueSyncMutation({
            id: `pos-${book.id}-${file.id}`,
            userId,
            method: "PUT",
            path: `/books/${book.id}/files/${file.id}/reading-position`,
            body,
            createdAt: new Date().toISOString(),
            description: `Save reading position for ${book.title}`,
          });
        }
      }
    },
    [book.id, book.title, file.id, isPdf, manifest, token, userId],
  );

  useEffect(() => {
    if (!manifest || loading) return;
    const t = setTimeout(() => {
      void persistPosition(chapterIndex, charOffset, pdfPage, progressPercentage);
    }, 600);
    return () => clearTimeout(t);
  }, [chapterIndex, charOffset, pdfPage, progressPercentage, manifest, loading, persistPosition]);

  // Automatic reading session tracking (excludes > 90s idle & backgrounding)
  useEffect(() => {
    if (!manifest || manifest.drmProtected || manifest.passwordRequired) return;
    let live = true;
    const startLoc = isPdf ? `page=${pdfPage}` : buildEpubCfi(chapterIndex, charOffset);
    api<{ id: string }>("/reading-sessions/start", token, {
      bookId: book.id,
      bookFileId: file.id,
      readingFormat: manifest.format,
      startLocation: startLoc,
      startChapter: currentChapter?.title || (isPdf ? `Page ${pdfPage}` : undefined),
      startProgress: progressPercentage,
      deviceInfo: Platform.OS,
      clientId: randomUUID(),
    })
      .then((res) => {
        if (live) sessionIdRef.current = res.id;
      })
      .catch(() => {});

    let appActive = AppState.currentState === "active";
    const sub = AppState.addEventListener("change", (s) => {
      appActive = s === "active";
      if (appActive) lastActivityTsRef.current = Date.now();
    });

    const hb = setInterval(() => {
      const sid = sessionIdRef.current;
      if (!sid || !appActive) return;
      const idleMs = Date.now() - lastActivityTsRef.current;
      const isIdle = idleMs > 90000;
      const pagesDelta = sessionPagesRef.current;
      sessionPagesRef.current = 0;
      void api(`/reading-sessions/${sid}/heartbeat`, token, {
        addActiveSeconds: isIdle ? 0 : 25,
        addPausedSeconds: isIdle ? 25 : 0,
        endLocation: isPdf ? `page=${pdfPage}` : buildEpubCfi(chapterIndex, charOffset),
        endChapter: currentChapter?.title || (isPdf ? `Page ${pdfPage}` : undefined),
        endProgress: progressPercentage,
        addPagesRead: pagesDelta,
        status: isIdle ? "PAUSED" : "ACTIVE",
      }).catch(() => {});
    }, 25000);

    return () => {
      live = false;
      sub.remove();
      clearInterval(hb);
      const sid = sessionIdRef.current;
      if (sid) {
        sessionIdRef.current = null;
        void api(`/reading-sessions/${sid}/end`, token, {
          addActiveSeconds: 5,
          endLocation: isPdf ? `page=${pdfPage}` : buildEpubCfi(chapterIndex, charOffset),
          endChapter: currentChapter?.title || undefined,
          endProgress: progressPercentage,
          timezone: Intl.DateTimeFormat().resolvedOptions().timeZone,
        }).catch(() => {});
      }
    };
    // Only start/end session per opened file
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [manifest?.fileId, manifest?.drmProtected, manifest?.passwordRequired]);

  const markUserActive = useCallback(() => {
    lastActivityTsRef.current = Date.now();
    const visitKey = isPdf ? `p:${pdfPage}` : `c:${chapterIndex}:${sliceIndex}`;
    if (lastPageVisitRef.current && lastPageVisitRef.current !== visitKey) {
      sessionPagesRef.current += 1;
    }
    lastPageVisitRef.current = visitKey;
  }, [isPdf, pdfPage, chapterIndex, sliceIndex]);

  const stepPage = useCallback(
    (dir: 1 | -1) => {
      if (!manifest) return;
      markUserActive();
      ambientAudio.playPageTurnSound(prefs.pageTurnSound);
      ambientAudio.triggerHaptic(prefs.hapticFeedback, "light");

      if (isPdf) {
        setPdfZoom(1);
        setPdfPan({ x: 0, y: 0 });
        setPdfPage((p) => Math.max(1, Math.min(manifest.totalPages, p + dir)));
        return;
      }

      const step = effectiveLayout === "double" ? 2 : 1;
      const nextSlice = sliceIndex + dir * step;
      if (nextSlice >= 0 && nextSlice < chapterSlices.length) {
        setCharOffset(chapterSlices[nextSlice].charStart);
      } else if (dir === 1 && chapterIndex + 1 < manifest.chapters.length) {
        setChapterIndex(chapterIndex + 1);
        setCharOffset(0);
      } else if (dir === -1 && chapterIndex > 0) {
        setChapterIndex(chapterIndex - 1);
        setCharOffset(Math.max(0, (manifest.chapters[chapterIndex - 1]?.plainText.length || 1) - 100));
      }
    },
    [
      manifest,
      markUserActive,
      prefs.pageTurnSound,
      prefs.hapticFeedback,
      isPdf,
      effectiveLayout,
      sliceIndex,
      chapterSlices,
      chapterIndex,
    ],
  );

  // Keyboard navigation on desktop/web
  useEffect(() => {
    if (Platform.OS !== "web" || typeof window === "undefined") return;
    const onKey = (e: KeyboardEvent) => {
      const tag = (e.target as HTMLElement | null)?.tagName;
      if (tag === "INPUT" || tag === "TEXTAREA") return;
      const rtl = manifest?.rtl && prefs.readingDirection !== "ltr";
      if (e.key === "ArrowRight" || e.key === "PageDown") {
        e.preventDefault();
        stepPage(rtl ? -1 : 1);
      } else if (e.key === "ArrowLeft" || e.key === "PageUp") {
        e.preventDefault();
        stepPage(rtl ? 1 : -1);
      } else if (e.key === "Escape") {
        setChromeVisible((v) => !v);
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [stepPage, manifest?.rtl, prefs.readingDirection]);

  // Register Phase E Narration Bridge
  useEffect(() => {
    if (!onRegisterPhaseE) return;
    const bridge: PhaseENarrationBridge = {
      getCurrentAnchor: () => ({
        format: isPdf ? "PDF" : "EPUB",
        bookId: book.id,
        bookFileId: file.id,
        chapterIndex,
        chapterHref: currentChapter?.href,
        chapterTitle: currentChapter?.title,
        cfi: isPdf ? undefined : buildEpubCfi(chapterIndex, charOffset),
        pageNumber: isPdf ? pdfPage : undefined,
        totalPages: manifest?.totalPages,
        charOffset,
        progressPercentage,
      }),
      jumpToAnchor: async (anchor) => {
        if (isPdf && anchor.pageNumber) setPdfPage(anchor.pageNumber);
        else {
          setChapterIndex(anchor.chapterIndex);
          setCharOffset(anchor.charOffset || 0);
        }
      },
      getChapterPlainText: (chIdx) => manifest?.chapters[chIdx]?.plainText || "",
      highlightNarrationSpan: (chIdx, charStart, charEnd) => {
        setNarrationSpan({ chapterIndex: chIdx, charStart, charEnd });
      },
      clearNarrationHighlight: () => setNarrationSpan(null),
      onNarrationStateChange: (isNarrating) => {
        if (prefs.ambientDuckOnNarration) {
          ambientAudio.setDuckedForNarration(isNarrating);
        }
      },
    };
    onRegisterPhaseE(bridge);
    return () => onRegisterPhaseE(null);
  }, [
    onRegisterPhaseE,
    book.id,
    file.id,
    isPdf,
    chapterIndex,
    currentChapter,
    charOffset,
    pdfPage,
    manifest,
    progressPercentage,
    prefs.ambientDuckOnNarration,
  ]);

  function jumpExploratory(nextCh: number, nextOff: number, nextPage: number, label: string) {
    setReturnPosition({
      chapterIndex,
      charOffset,
      pdfPage,
      label: isPdf ? `Page ${pdfPage}` : currentChapter?.title || `Ch ${chapterIndex + 1}`,
    });
    setChapterIndex(nextCh);
    setCharOffset(nextOff);
    setPdfPage(nextPage);
    setNotice(`Jumped to ${label}`);
  }

  const currentLocValue = isPdf ? `page=${pdfPage}` : buildEpubCfi(chapterIndex, charOffset);
  const existingBookmark = bookmarks.find(
    (b) =>
      b.location_value === currentLocValue ||
      (isPdf && b.page_number === pdfPage) ||
      (!isPdf && b.chapter_index === chapterIndex && Math.abs((parseEpubCfi(b.location_value)?.charOffset || 0) - charOffset) < 400),
  );

  async function toggleBookmark() {
    ambientAudio.triggerHaptic(prefs.hapticFeedback, "medium");
    if (existingBookmark) {
      try {
        await api(`/books/${book.id}/bookmarks/${existingBookmark.id}`, token, undefined, undefined, false, "DELETE");
        await loadJournalEntries();
        setNotice("Bookmark removed.");
      } catch (e) {
        setNotice(e instanceof Error ? e.message : "Could not remove bookmark.");
      }
      return;
    }
    const clientId = randomUUID();
    const payloadBody = {
      bookFileId: file.id,
      label: isPdf ? `Page ${pdfPage}` : currentChapter?.title || `Chapter ${chapterIndex + 1}`,
      locationType: isPdf ? "PDF_PAGE" : manifest?.format === "TXT" ? "TXT_OFFSET" : "EPUB_CFI",
      locationValue: currentLocValue,
      pageNumber: isPdf ? pdfPage : Math.max(1, sliceIndex + 1),
      chapterTitle: currentChapter?.title || (isPdf ? `Page ${pdfPage}` : undefined),
      chapterIndex,
      clientId,
    };
    try {
      await api(`/journal/books/${book.id}/bookmarks`, token, payloadBody);
      await loadJournalEntries();
      setNotice("Bookmark saved to Reading Journal.");
    } catch (e) {
      if (e instanceof OfflineError) {
        await enqueueSyncMutation({
          id: clientId,
          userId,
          method: "POST",
          path: `/journal/books/${book.id}/bookmarks`,
          body: payloadBody,
          createdAt: new Date().toISOString(),
          description: `Bookmark in ${book.title}`,
        });
        setNotice("Offline: bookmark queued to sync.");
      }
    }
  }

  async function createHighlight(color: HighlightColorKey, noteText?: string, favQuote = false) {
    if (!selectionState) return;
    const text = selectionState.text.trim();
    if (!text) return;
    const clientId = randomUUID();
    const startOff = selectionState.paragraphOffset;
    const endOff = startOff + text.length;
    const body = {
      bookFileId: file.id,
      selectedText: text,
      locationType: isPdf ? "PDF_PAGE" : manifest?.format === "TXT" ? "TXT_OFFSET" : "EPUB_CFI",
      startLocation: isPdf ? `page=${pdfPage}` : buildEpubCfi(chapterIndex, startOff),
      endLocation: isPdf ? `page=${pdfPage}` : buildEpubCfi(chapterIndex, endOff),
      pageNumber: isPdf ? pdfPage : sliceIndex + 1,
      color,
      annotationNote: noteText || null,
      chapterTitle: currentChapter?.title || (isPdf ? `Page ${pdfPage}` : undefined),
      chapterIndex,
      customLabel: prefs.highlightLabels[color],
      isFavoriteQuote: favQuote,
      clientId,
    };
    try {
      if (selectionState.existingHighlight) {
        await api(
          `/journal/books/${book.id}/highlights/${selectionState.existingHighlight.id}`,
          token,
          {
            color,
            annotationNote: noteText ?? selectionState.existingHighlight.annotation_note,
            isFavoriteQuote: favQuote || selectionState.existingHighlight.is_favorite_quote,
          },
          undefined,
          false,
          "PATCH",
        );
      } else {
        await api(`/journal/books/${book.id}/highlights`, token, body);
        if (noteText) {
          await api(`/journal/books/${book.id}/annotations`, token, {
            bookFileId: file.id,
            type: favQuote ? "QUOTE" : "NOTE",
            selectedText: text,
            noteText,
            color,
            pageNumber: isPdf ? pdfPage : sliceIndex + 1,
            chapterTitle: currentChapter?.title,
            chapterIndex,
            clientId: randomUUID(),
          });
        }
      }
      await loadJournalEntries();
      setSelectionState(null);
      setAnnotationModalOpen(false);
      setAnnotationDraft("");
      setNotice(
        favQuote
          ? "Saved as favourite quotation & highlight in Journal."
          : "Highlight synchronized to Reading Journal.",
      );
    } catch (e) {
      if (e instanceof OfflineError) {
        await enqueueSyncMutation({
          id: clientId,
          userId,
          method: "POST",
          path: `/journal/books/${book.id}/highlights`,
          body,
          createdAt: new Date().toISOString(),
          description: `Highlight in ${book.title}`,
        });
        setSelectionState(null);
        setNotice("Offline: highlight queued to sync.");
      } else {
        setNotice(e instanceof Error ? e.message : "Could not save highlight.");
      }
    }
  }

  async function removeHighlight(h: HighlightEntry) {
    try {
      await api(`/books/${book.id}/highlights/${h.id}`, token, undefined, undefined, false, "DELETE");
      await loadJournalEntries();
      setSelectionState(null);
      setNotice("Highlight removed.");
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not remove highlight.");
    }
  }

  async function lookupDictionary(text: string) {
    const word = text.trim().split(/\s+/)[0]?.replace(/[^a-zA-Z'-]/g, "");
    if (!word) return;
    try {
      const res = await fetch(`https://api.dictionaryapi.dev/api/v2/entries/en/${encodeURIComponent(word)}`);
      if (!res.ok) throw Error("Not found");
      const data = await res.json();
      const def =
        data?.[0]?.meanings?.[0]?.definitions?.[0]?.definition ||
        "No definition available.";
      setDictionaryResult({ word, definition: def });
    } catch {
      setDictionaryResult({
        word,
        definition: "Dictionary definition unavailable offline or word not listed. Try Ask AI for contextual explanation.",
      });
    }
  }

  async function runSearch() {
    if (searchQuery.trim().length < 2) return;
    setSearchBusy(true);
    setSearchNotice("");
    try {
      const res = await api<{
        searchable: boolean;
        reason?: string;
        matches: SearchMatch[];
      }>(
        `/books/${book.id}/files/${file.id}/search?q=${encodeURIComponent(searchQuery.trim())}`,
        token,
        undefined,
        undefined,
        false,
        undefined,
        pdfPassword ? { "X-Document-Password": pdfPassword } : undefined,
      );
      if (!res.searchable) {
        setSearchMatches([]);
        setSearchNotice(res.reason || "Book text is not searchable.");
      } else {
        setSearchMatches(res.matches);
        if (!res.matches.length) setSearchNotice("No matching passages found.");
      }
    } catch (e) {
      setSearchNotice(e instanceof Error ? e.message : "Search failed.");
    } finally {
      setSearchBusy(false);
    }
  }

  // Conventional swipe / PDF zoom & pan responder
  const conventionalPan = useMemo(
    () =>
      PanResponder.create({
        onStartShouldSetPanResponder: () => false,
        onMoveShouldSetPanResponder: (e, g) => {
          if (e.nativeEvent.touches?.length >= 2) return true;
          if (isPdf && pdfZoom > 1.05) return Math.hypot(g.dx, g.dy) > 6;
          return (
            effectiveLayout !== "scroll" &&
            Math.abs(g.dx) > 18 &&
            Math.abs(g.dx) > Math.abs(g.dy) * 1.4
          );
        },
        onPanResponderGrant: () => {
          pinchDistRef.current = 0;
        },
        onPanResponderMove: (e, g) => {
          const touches = e.nativeEvent.touches;
          if (isPdf && touches && touches.length >= 2) {
            const d = Math.hypot(
              touches[0].pageX - touches[1].pageX,
              touches[0].pageY - touches[1].pageY,
            );
            if (pinchDistRef.current) {
              setPdfZoom((z) =>
                Math.max(1, Math.min(3, (z * d) / pinchDistRef.current)),
              );
            }
            pinchDistRef.current = d;
          } else if (isPdf && pdfZoom > 1.05) {
            setPdfPan((p) => ({
              x: Math.max(-280, Math.min(280, p.x + g.vx * 8)),
              y: Math.max(-360, Math.min(360, p.y + g.vy * 8)),
            }));
          }
        },
        onPanResponderRelease: (_, g) => {
          if (isPdf && pdfZoom > 1.05) return;
          if (effectiveLayout !== "scroll" && Math.abs(g.dx) > 45) {
            const rtl = manifest?.rtl && prefs.readingDirection !== "ltr";
            const forward = g.dx < 0 ? 1 : -1;
            stepPage((rtl ? -forward : forward) as 1 | -1);
          }
        },
      }),
    [isPdf, pdfZoom, effectiveLayout, manifest?.rtl, prefs.readingDirection, stepPage],
  );

  // Render a single EPUB/TXT page slice with inline highlights, search emphasis, and narration marker
  function renderSlice(sliceIdx: number) {
    const slice = chapterSlices[sliceIdx];
    if (!slice || !currentChapter) return null;
    const isRtl =
      prefs.readingDirection === "rtl" ||
      (prefs.readingDirection === "auto" && currentChapter.rtl);
    const fontFam = resolveFontFamily(prefs.fontFamily);
    const chHighlights = highlights.filter(
      (h) => h.chapter_index == null || h.chapter_index === chapterIndex,
    );

    return (
      <View
        key={sliceIdx}
        style={{
          flex: 1,
          paddingHorizontal: prefs.pageMargins,
          paddingVertical: 14,
          gap: prefs.paragraphSpacing,
        }}
      >
        <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center" }}>
          <Text numberOfLines={1} style={{ fontFamily: "Mono", fontSize: 10, color: paper.meta, flex: 1 }}>
            {currentChapter.title.toUpperCase()}
          </Text>
          {existingBookmark && sliceIdx === sliceIndex && (
            <Text style={{ fontFamily: "Mono", fontSize: 12, color: c.accent }}>🔖</Text>
          )}
        </View>

        {slice.paragraphs.map((para, pIdx) => {
          const matchingHighlight = chHighlights.find((h) =>
            para.includes(h.selected_text.slice(0, 40)),
          );
          const hasEmphasized =
            emphasizedTerm &&
            para.toLowerCase().includes(emphasizedTerm.toLowerCase());
          const hasNarration =
            narrationSpan &&
            narrationSpan.chapterIndex === chapterIndex &&
            slice.charStart <= narrationSpan.charEnd &&
            slice.charEnd >= narrationSpan.charStart;
          const swatch = matchingHighlight
            ? HIGHLIGHT_SWATCHES[matchingHighlight.color as HighlightColorKey] ||
              HIGHLIGHT_SWATCHES.YELLOW
            : null;

          return (
            <Pressable
              key={pIdx}
              onLongPress={() => {
                // Capture browser selection if available, otherwise select paragraph cleanly
                const winSel =
                  Platform.OS === "web" && typeof window !== "undefined"
                    ? window.getSelection()?.toString().trim()
                    : "";
                setSelectionState({
                  text: winSel || para,
                  paragraphOffset: slice.charStart,
                  existingHighlight: matchingHighlight,
                });
              }}
              onPress={() => {
                if (Platform.OS === "web" && typeof window !== "undefined") {
                  const winSel = window.getSelection()?.toString().trim();
                  if (winSel && winSel.length >= 2) {
                    setSelectionState({
                      text: winSel,
                      paragraphOffset: slice.charStart,
                      existingHighlight: matchingHighlight,
                    });
                    return;
                  }
                }
                if (matchingHighlight) {
                  setSelectionState({
                    text: matchingHighlight.selected_text,
                    paragraphOffset: slice.charStart,
                    existingHighlight: matchingHighlight,
                  });
                  return;
                }
                setChromeVisible((v) => !v);
              }}
              style={{
                backgroundColor: swatch
                  ? `${swatch.hex}66`
                  : hasEmphasized
                    ? "#F6E27F55"
                    : hasNarration
                      ? "#C29B4733"
                      : "transparent",
                borderLeftWidth: swatch ? 3 : 0,
                borderLeftColor: swatch ? swatch.border : "transparent",
                paddingLeft: swatch ? 8 : 0,
                borderRadius: 4,
              }}
            >
              <Text
                selectable
                style={{
                  fontFamily: fontFam,
                  fontSize: prefs.fontSize,
                  fontWeight: prefs.fontWeight,
                  lineHeight: prefs.fontSize * prefs.lineSpacing,
                  letterSpacing: prefs.letterSpacing,
                  textAlign: prefs.textAlign,
                  color: paper.text,
                  writingDirection: isRtl ? "rtl" : "ltr",
                }}
              >
                {prefs.paragraphIndent ? `    ${para}` : para}
              </Text>
              {matchingHighlight?.annotation_note && (
                <Text style={{ fontFamily: "Italic", fontSize: 12, color: paper.accent, marginTop: 3 }}>
                  ✎ {matchingHighlight.annotation_note}
                </Text>
              )}
            </Pressable>
          );
        })}

        <View style={{ marginTop: "auto", flexDirection: "row", justifyContent: "space-between", paddingTop: 8 }}>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: paper.meta }}>
            Section {sliceIdx + 1} / {Math.max(1, chapterSlices.length)}
          </Text>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: paper.meta }}>
            {Math.round(progressPercentage)}%
          </Text>
        </View>
      </View>
    );
  }

  function renderContentLayer() {
    if (loading) {
      return (
        <View style={{ flex: 1, justifyContent: "center", alignItems: "center", gap: 10 }}>
          <ActivityIndicator color={c.brass} />
          <Text style={{ fontFamily: "Body", color: paper.meta }}>Opening {book.title}…</Text>
        </View>
      );
    }
    if (error) {
      return (
        <View style={{ flex: 1, justifyContent: "center", alignItems: "center", padding: 24, gap: 12 }}>
          <Text style={{ fontFamily: "Title", fontSize: 22, color: paper.text, textAlign: "center" }}>
            Unable to Open Ebook
          </Text>
          <Text style={{ fontFamily: "Body", fontSize: 14, color: c.accent, textAlign: "center" }}>
            {error}
          </Text>
          <Pressable
            onPress={() => void loadDocumentAndPosition(pdfPassword)}
            style={{ backgroundColor: c.accent, paddingHorizontal: 15, paddingVertical: 10, borderRadius: 8 }}
          >
            <Text style={{ color: "#fff" }}>Retry</Text>
          </Pressable>
        </View>
      );
    }

    if (isPdf) {
      return (
        <View style={{ flex: 1, backgroundColor: paper.bg, justifyContent: "center", alignItems: "center", overflow: "hidden" }}>
          <Pressable
            onPress={() => {
              const now = Date.now();
              if (now - lastTapTsRef.current < 280) {
                setPdfZoom((z) => (z > 1.1 ? 1 : 1.85));
                setPdfPan({ x: 0, y: 0 });
              } else {
                setChromeVisible((v) => !v);
              }
              lastTapTsRef.current = now;
            }}
            style={{ width: "100%", height: "100%", justifyContent: "center", alignItems: "center" }}
          >
            {pdfImageUri ? (
              <Image
                source={{ uri: pdfImageUri }}
                resizeMode="contain"
                style={{
                  width: "96%",
                  height: "96%",
                  transform: [
                    { translateX: pdfPan.x },
                    { translateY: pdfPan.y },
                    { scale: pdfZoom },
                  ],
                }}
              />
            ) : (
              <ActivityIndicator color={c.brass} />
            )}
          </Pressable>
          {/* PDF Zoom & Text Layer Controls */}
          <View style={{ position: "absolute", bottom: 10, right: 12, flexDirection: "row", gap: 6 }}>
            <Pressable
              onPress={() => setPdfZoom((z) => Math.max(1, Number((z - 0.35).toFixed(2))))}
              style={{ backgroundColor: "#241812CC", paddingHorizontal: 10, paddingVertical: 6, borderRadius: 7 }}
            >
              <Text style={{ color: "#fff", fontFamily: "Mono" }}>−</Text>
            </Pressable>
            <Pressable
              onPress={() => { setPdfZoom(1); setPdfPan({ x: 0, y: 0 }); }}
              style={{ backgroundColor: "#241812CC", paddingHorizontal: 10, paddingVertical: 6, borderRadius: 7 }}
            >
              <Text style={{ color: "#fff", fontFamily: "Mono", fontSize: 12 }}>{Math.round(pdfZoom * 100)}%</Text>
            </Pressable>
            <Pressable
              onPress={() => setPdfZoom((z) => Math.min(3, Number((z + 0.35).toFixed(2))))}
              style={{ backgroundColor: "#241812CC", paddingHorizontal: 10, paddingVertical: 6, borderRadius: 7 }}
            >
              <Text style={{ color: "#fff", fontFamily: "Mono" }}>+</Text>
            </Pressable>
            <Pressable
              onPress={() => setShowPdfTextSheet(true)}
              style={{ backgroundColor: c.brass, paddingHorizontal: 10, paddingVertical: 6, borderRadius: 7 }}
            >
              <Text style={{ color: "#241812", fontSize: 12, fontWeight: "600" }}>Select Text</Text>
            </Pressable>
          </View>
        </View>
      );
    }

    if (effectiveLayout === "scroll") {
      return (
        <ScrollView
          style={{ flex: 1, backgroundColor: paper.bg }}
          contentContainerStyle={{ maxWidth: 740, alignSelf: "center", width: "100%", paddingVertical: 16 }}
        >
          {chapterSlices.map((_, i) => renderSlice(i))}
        </ScrollView>
      );
    }

    if (effectiveLayout === "double" && sliceIndex + 1 < chapterSlices.length) {
      return (
        <View style={{ flex: 1, flexDirection: "row", backgroundColor: paper.bg }}>
          <View style={{ flex: 1, borderRightWidth: 1, borderRightColor: paper.border }}>
            {renderSlice(sliceIndex)}
          </View>
          <View style={{ flex: 1 }}>{renderSlice(sliceIndex + 1)}</View>
        </View>
      );
    }

    return (
      <View style={{ flex: 1, backgroundColor: paper.bg, maxWidth: 740, width: "100%", alignSelf: "center" }}>
        {renderSlice(sliceIndex)}
      </View>
    );
  }

  const canPrev = isPdf
    ? pdfPage > 1
    : chapterIndex > 0 || sliceIndex > 0;
  const canNext = isPdf
    ? !!manifest && pdfPage < manifest.totalPages
    : !!manifest &&
      (sliceIndex + (effectiveLayout === "double" ? 2 : 1) < chapterSlices.length ||
        chapterIndex + 1 < manifest.chapters.length);

  const chapterVoiceNotes = voiceNotes.filter(
    (v) => !v.chapter_title || v.chapter_title === currentChapter?.title,
  );

  return (
    <View style={{ flex: 1, backgroundColor: paper.bg }}>
      {/* Main Reading Area */}
      <View style={{ flex: 1 }} {...(mode === "conventional" ? conventionalPan.panHandlers : {})}>
        {mode === "immersive" ? (
          <ImmersiveBook3D
            book={book}
            token={token}
            prefs={prefs}
            phaseCFigure={phaseCFigure}
            progressRatio={progressPercentage / 100}
            reduceMotion={reduceMotion}
            canPrev={canPrev}
            canNext={canNext}
            isRtl={manifest?.rtl && prefs.readingDirection !== "ltr"}
            onTurnCommit={(dir) => stepPage(dir)}
            onCenterTap={() => setChromeVisible((v) => !v)}
            onFallbackConventional={() => setMode("conventional")}
          >
            {renderContentLayer()}
          </ImmersiveBook3D>
        ) : (
          <View style={{ flex: 1, position: "relative" }}>
            {renderContentLayer()}
            {/* Edge tap zones in Conventional paginated mode */}
            {effectiveLayout !== "scroll" && !isPdf && (
              <>
                <Pressable
                  accessibilityLabel="Previous page"
                  onPress={() => stepPage(manifest?.rtl && prefs.readingDirection !== "ltr" ? 1 : -1)}
                  style={{ position: "absolute", left: 0, top: 60, bottom: 60, width: 34 }}
                />
                <Pressable
                  accessibilityLabel="Next page"
                  onPress={() => stepPage(manifest?.rtl && prefs.readingDirection !== "ltr" ? -1 : 1)}
                  style={{ position: "absolute", right: 0, top: 60, bottom: 60, width: 34 }}
                />
              </>
            )}
          </View>
        )}
      </View>

      {/* Top Reader Toolbar */}
      {chromeVisible && (
        <View
          style={{
            position: "absolute",
            top: 0,
            left: 0,
            right: 0,
            backgroundColor: `${c.paper}F2`,
            borderBottomWidth: 1,
            borderBottomColor: c.line,
            paddingHorizontal: 12,
            paddingVertical: 8,
            flexDirection: "row",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 8,
            flexWrap: "wrap",
          }}
        >
          <View style={{ flexDirection: "row", alignItems: "center", gap: 8, flex: 1, minWidth: 180 }}>
            <Pressable
              accessibilityRole="button"
              onPress={onExit}
              style={{ paddingHorizontal: 10, paddingVertical: 7, backgroundColor: c.well, borderRadius: 7 }}
            >
              <Text style={{ color: c.ink, fontSize: 13 }}>‹ Back</Text>
            </Pressable>
            <Pressable onPress={() => setTocOpen(true)} style={{ flex: 1 }}>
              <Text numberOfLines={1} style={{ fontFamily: "Title", fontSize: 17, color: c.ink }}>
                {book.title}
              </Text>
              <Text numberOfLines={1} style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
                {isPdf
                  ? `Page ${pdfPage} of ${manifest?.totalPages || 1}`
                  : currentChapter?.title || "Table of Contents ▾"}
              </Text>
            </Pressable>
          </View>

          <View style={{ flexDirection: "row", gap: 6, flexWrap: "wrap", alignItems: "center" }}>
            <Pressable
              accessibilityRole="button"
              onPress={() =>
                setMode((m) => (m === "conventional" ? "immersive" : "conventional"))
              }
              style={{
                paddingHorizontal: 10,
                paddingVertical: 7,
                borderRadius: 7,
                backgroundColor: mode === "immersive" ? c.wood : c.accent,
              }}
            >
              <Text style={{ color: "#fffaf1", fontSize: 12, fontWeight: "600" }}>
                {mode === "immersive" ? "3D Book · Switch 2D" : "2D · Switch 3D"}
              </Text>
            </Pressable>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="Toggle bookmark"
              onPress={() => void toggleBookmark()}
              style={{
                paddingHorizontal: 9,
                paddingVertical: 7,
                borderRadius: 7,
                backgroundColor: existingBookmark ? c.brass : c.well,
              }}
            >
              <Text style={{ color: existingBookmark ? "#241812" : c.ink, fontSize: 12 }}>
                {existingBookmark ? "🔖 Saved" : "Bookmark"}
              </Text>
            </Pressable>
            <Pressable
              accessibilityRole="button"
              onPress={() => setSearchOpen(true)}
              style={{ paddingHorizontal: 9, paddingVertical: 7, borderRadius: 7, backgroundColor: c.well }}
            >
              <Text style={{ color: c.ink, fontSize: 12 }}>Search</Text>
            </Pressable>
            <Pressable
              accessibilityRole="button"
              onPress={() => {
                setAiSelectedPassage(undefined);
                setAiOpen(true);
              }}
              style={{ paddingHorizontal: 9, paddingVertical: 7, borderRadius: 7, backgroundColor: c.well }}
            >
              <Text style={{ color: c.ink, fontSize: 12 }}>Ask AI</Text>
            </Pressable>
            <Pressable
              accessibilityRole="button"
              onPress={onOpenCustomize}
              style={{ paddingHorizontal: 9, paddingVertical: 7, borderRadius: 7, backgroundColor: c.well }}
            >
              <Text style={{ color: c.ink, fontSize: 12 }}>Aa / Env</Text>
            </Pressable>
            <Pressable
              accessibilityRole="button"
              onPress={() => onOpenJournal(book)}
              style={{ paddingHorizontal: 9, paddingVertical: 7, borderRadius: 7, backgroundColor: c.well }}
            >
              <Text style={{ color: c.ink, fontSize: 12 }}>
                Journal{chapterVoiceNotes.length ? ` (${chapterVoiceNotes.length}🎙)` : ""}
              </Text>
            </Pressable>
            <Pressable
              accessibilityRole="button"
              onPress={() => setChromeVisible(false)}
              style={{ paddingHorizontal: 9, paddingVertical: 7, borderRadius: 7, backgroundColor: c.well }}
            >
              <Text style={{ color: c.meta, fontSize: 12 }}>Focus</Text>
            </Pressable>
          </View>
        </View>
      )}

      {/* Notice / Return-to-Previous-Position Pill */}
      {(!!notice || !!returnPosition) && (
        <View
          style={{
            position: "absolute",
            top: chromeVisible ? 64 : 14,
            alignSelf: "center",
            flexDirection: "row",
            gap: 8,
            backgroundColor: c.paper,
            borderWidth: 1,
            borderColor: c.brass,
            paddingHorizontal: 12,
            paddingVertical: 7,
            borderRadius: 20,
          }}
        >
          {!!notice && <Text style={{ color: c.ink, fontSize: 12 }}>{notice}</Text>}
          {returnPosition && (
            <Pressable
              onPress={() => {
                setChapterIndex(returnPosition.chapterIndex);
                setCharOffset(returnPosition.charOffset);
                setPdfPage(returnPosition.pdfPage);
                setReturnPosition(null);
                setNotice("");
              }}
            >
              <Text style={{ color: c.accent, fontWeight: "600", fontSize: 12 }}>
                ↩ Return to {returnPosition.label}
              </Text>
            </Pressable>
          )}
          <Pressable onPress={() => { setNotice(""); setEmphasizedTerm(""); }}>
            <Text style={{ color: c.meta, fontSize: 12 }}>✕</Text>
          </Pressable>
        </View>
      )}

      {/* Final-page Completion Offer (never auto-completes without confirmation!) */}
      {isAtFinalPage && !finishPromptDismissed && book.readingStatus !== "COMPLETED" && (
        <View
          style={{
            position: "absolute",
            bottom: chromeVisible ? 88 : 22,
            alignSelf: "center",
            backgroundColor: c.paper,
            borderWidth: 1,
            borderColor: c.brass,
            borderRadius: 12,
            padding: 13,
            gap: 8,
            maxWidth: 420,
          }}
        >
          <Text style={{ fontFamily: "Title", fontSize: 18, color: c.ink }}>
            Reached the final page of {book.title}
          </Text>
          <View style={{ flexDirection: "row", gap: 8 }}>
            <Pressable
              onPress={() =>
                onRequestComplete(
                  book,
                  manifest?.totalPages || book.totalPages || pdfPage,
                  manifest?.totalPages || book.totalPages || pdfPage,
                )
              }
              style={{ backgroundColor: c.accent, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}
            >
              <Text style={{ color: "#fffaf1", fontSize: 13, fontWeight: "600" }}>
                Confirm Completion & Review
              </Text>
            </Pressable>
            <Pressable
              onPress={() => setFinishPromptDismissed(true)}
              style={{ backgroundColor: c.well, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}
            >
              <Text style={{ color: c.ink, fontSize: 13 }}>Not yet</Text>
            </Pressable>
          </View>
        </View>
      )}

      {/* Bottom Progress & Quick Navigation Bar */}
      {chromeVisible && (
        <View
          style={{
            position: "absolute",
            bottom: 0,
            left: 0,
            right: 0,
            backgroundColor: `${c.paper}F2`,
            borderTopWidth: 1,
            borderTopColor: c.line,
            paddingHorizontal: 14,
            paddingVertical: 8,
            gap: 4,
          }}
        >
          <View style={{ flexDirection: "row", alignItems: "center", gap: 10 }}>
            <Pressable
              disabled={!canPrev}
              onPress={() => stepPage(-1)}
              style={{ paddingHorizontal: 10, paddingVertical: 6, backgroundColor: c.well, borderRadius: 6, opacity: canPrev ? 1 : 0.4 }}
            >
              <Text style={{ color: c.ink, fontFamily: "Mono", fontSize: 12 }}>‹ Prev</Text>
            </Pressable>
            <Slider
              accessibilityLabel="Reading progress"
              style={{ flex: 1 }}
              minimumValue={0}
              maximumValue={isPdf ? Math.max(1, manifest?.totalPages || 1) : Math.max(1, (manifest?.chapters.length || 1) - 1)}
              step={1}
              value={isPdf ? pdfPage : chapterIndex}
              onSlidingComplete={(val) => {
                if (isPdf) {
                  jumpExploratory(0, 0, Math.max(1, Math.round(val)), `Page ${Math.round(val)}`);
                } else {
                  const ch = Math.round(val);
                  jumpExploratory(ch, 0, 1, manifest?.chapters[ch]?.title || `Chapter ${ch + 1}`);
                }
              }}
              minimumTrackTintColor={c.accent}
              thumbTintColor={c.brass}
            />
            <Pressable
              disabled={!canNext}
              onPress={() => stepPage(1)}
              style={{ paddingHorizontal: 10, paddingVertical: 6, backgroundColor: c.well, borderRadius: 6, opacity: canNext ? 1 : 0.4 }}
            >
              <Text style={{ color: c.ink, fontFamily: "Mono", fontSize: 12 }}>Next ›</Text>
            </Pressable>
          </View>
          <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 8 }}>
            <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
              {Math.round(progressPercentage)}% · {isPdf ? `Page ${pdfPage}/${manifest?.totalPages || 1}` : `Ch ${chapterIndex + 1}/${manifest?.totalChapters || 1}`}
            </Text>
            <View style={{ flexDirection: "row", alignItems: "center", gap: 12 }}>
              <Pressable
                accessibilityRole="button"
                onPress={() =>
                  void persistPosition(chapterIndex, charOffset, pdfPage, progressPercentage).then(
                    () => setNotice("Position saved"),
                  )
                }
              >
                <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.ink }}>
                  Save position
                </Text>
              </Pressable>
              <Pressable onPress={() => onOpenSessions(book)}>
                <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.accent }}>
                  Session & Focus Timer ▸
                </Text>
              </Pressable>
            </View>
          </View>
        </View>
      )}

      {/* Passage Selection Action Bar */}
      {selectionState && (
        <Modal visible transparent animationType="fade" onRequestClose={() => setSelectionState(null)}>
          <Pressable
            onPress={() => setSelectionState(null)}
            style={{ flex: 1, backgroundColor: "#00000066", justifyContent: "flex-end", padding: 14 }}
          >
            <Pressable
              onPress={(e) => e.stopPropagation()}
              style={{
                backgroundColor: c.paper,
                borderRadius: 14,
                borderWidth: 1,
                borderColor: c.line,
                padding: 16,
                gap: 12,
                maxWidth: 620,
                width: "100%",
                alignSelf: "center",
              }}
            >
              <Text numberOfLines={3} style={{ fontFamily: "Italic", fontSize: 14, color: c.body }}>
                “{selectionState.text}”
              </Text>
              <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
                {(Object.keys(HIGHLIGHT_SWATCHES) as HighlightColorKey[]).map((key) => (
                  <Pressable
                    key={key}
                    accessibilityLabel={`Highlight ${HIGHLIGHT_SWATCHES[key].name}`}
                    onPress={() => void createHighlight(key)}
                    style={{
                      flexDirection: "row",
                      alignItems: "center",
                      gap: 5,
                      paddingHorizontal: 10,
                      paddingVertical: 7,
                      borderRadius: 16,
                      backgroundColor: HIGHLIGHT_SWATCHES[key].hex,
                      borderWidth: 1,
                      borderColor: HIGHLIGHT_SWATCHES[key].border,
                    }}
                  >
                    <Text style={{ color: "#241812", fontSize: 12, fontWeight: "600" }}>
                      {prefs.highlightLabels[key] || HIGHLIGHT_SWATCHES[key].name}
                    </Text>
                  </Pressable>
                ))}
              </View>
              <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
                <Pressable
                  onPress={() => {
                    setAnnotationDraft(selectionState.existingHighlight?.annotation_note || "");
                    setAnnotationModalOpen(true);
                  }}
                  style={{ backgroundColor: c.accent, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}
                >
                  <Text style={{ color: "#fffaf1", fontSize: 13 }}>Add Annotation</Text>
                </Pressable>
                <Pressable
                  onPress={() => void createHighlight("BLUE", undefined, true)}
                  style={{ backgroundColor: c.brass, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}
                >
                  <Text style={{ color: "#241812", fontSize: 13, fontWeight: "600" }}>Save Favourite Quote</Text>
                </Pressable>
                <Pressable
                  onPress={() => {
                    void Clipboard.setStringAsync(selectionState.text);
                    setNotice("Passage copied.");
                    setSelectionState(null);
                  }}
                  style={{ backgroundColor: c.well, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}
                >
                  <Text style={{ color: c.ink, fontSize: 13 }}>Copy</Text>
                </Pressable>
                <Pressable
                  onPress={() => void lookupDictionary(selectionState.text)}
                  style={{ backgroundColor: c.well, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}
                >
                  <Text style={{ color: c.ink, fontSize: 13 }}>Define</Text>
                </Pressable>
                <Pressable
                  onPress={() => {
                    const txt = selectionState.text;
                    setSelectionState(null);
                    setAiSelectedPassage(txt);
                    setAiOpen(true);
                  }}
                  style={{ backgroundColor: c.well, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}
                >
                  <Text style={{ color: c.ink, fontSize: 13 }}>Ask AI</Text>
                </Pressable>
                {selectionState.existingHighlight && (
                  <Pressable
                    onPress={() => void removeHighlight(selectionState.existingHighlight!)}
                    style={{ backgroundColor: "#7A2E2422", paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}
                  >
                    <Text style={{ color: c.accent, fontSize: 13 }}>Remove Highlight</Text>
                  </Pressable>
                )}
              </View>
            </Pressable>
          </Pressable>
        </Modal>
      )}

      {/* Annotation Modal */}
      <Modal visible={annotationModalOpen} transparent animationType="fade" onRequestClose={() => setAnnotationModalOpen(false)}>
        <View style={{ flex: 1, backgroundColor: "#00000080", justifyContent: "center", padding: 18 }}>
          <View style={{ backgroundColor: c.paper, borderRadius: 14, padding: 18, gap: 10, maxWidth: 480, width: "100%", alignSelf: "center" }}>
            <Text style={{ fontFamily: "Title", fontSize: 20, color: c.ink }}>Passage Annotation</Text>
            <TextInput
              multiline
              value={annotationDraft}
              onChangeText={setAnnotationDraft}
              placeholder="Write your thoughts on this passage…"
              placeholderTextColor={c.meta}
              style={{
                minHeight: 100,
                backgroundColor: c.well,
                borderColor: c.line,
                borderWidth: 1,
                borderRadius: 8,
                padding: 12,
                color: c.ink,
              }}
            />
            <View style={{ flexDirection: "row", gap: 8 }}>
              <Pressable
                onPress={() => void createHighlight((selectionState?.existingHighlight?.color as HighlightColorKey) || "YELLOW", annotationDraft)}
                style={{ backgroundColor: c.accent, paddingHorizontal: 14, paddingVertical: 10, borderRadius: 8 }}
              >
                <Text style={{ color: "#fff" }}>Save Annotation</Text>
              </Pressable>
              <Pressable
                onPress={() => setAnnotationModalOpen(false)}
                style={{ backgroundColor: c.well, paddingHorizontal: 14, paddingVertical: 10, borderRadius: 8 }}
              >
                <Text style={{ color: c.ink }}>Cancel</Text>
              </Pressable>
            </View>
          </View>
        </View>
      </Modal>

      {/* Dictionary Modal */}
      <Modal visible={!!dictionaryResult} transparent animationType="fade" onRequestClose={() => setDictionaryResult(null)}>
        <Pressable onPress={() => setDictionaryResult(null)} style={{ flex: 1, backgroundColor: "#00000070", justifyContent: "center", padding: 20 }}>
          {dictionaryResult && (
            <View style={{ backgroundColor: c.paper, borderRadius: 12, padding: 18, maxWidth: 420, alignSelf: "center", gap: 8 }}>
              <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>{dictionaryResult.word}</Text>
              <Text style={{ fontFamily: "Body", fontSize: 14, color: c.body, lineHeight: 20 }}>{dictionaryResult.definition}</Text>
            </View>
          )}
        </Pressable>
      </Modal>

      {/* Table of Contents & Bookmarks / Highlights Navigation Drawer */}
      <Modal visible={tocOpen} transparent animationType="slide" onRequestClose={() => setTocOpen(false)}>
        <View style={{ flex: 1, backgroundColor: "#00000070", justifyContent: "center", padding: 16 }}>
          <View style={{ backgroundColor: c.paper, borderRadius: 14, padding: 18, maxHeight: "86%", maxWidth: 560, width: "100%", alignSelf: "center", gap: 10 }}>
            <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center" }}>
              <Text style={{ fontFamily: "Title", fontSize: 24, color: c.ink }}>Contents & Markers</Text>
              <Pressable onPress={() => setTocOpen(false)}><Text style={{ color: c.meta, fontSize: 16 }}>✕</Text></Pressable>
            </View>
            <ScrollView contentContainerStyle={{ gap: 6 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>TABLE OF CONTENTS</Text>
              {(manifest?.toc || []).map((item, i) => (
                <Pressable
                  key={`${item.href}-${i}`}
                  onPress={() => {
                    setTocOpen(false);
                    if (isPdf) jumpExploratory(0, 0, Math.max(1, item.pageNumber), item.title);
                    else jumpExploratory(item.chapterIndex, 0, 1, item.title);
                  }}
                  style={{
                    paddingVertical: 9,
                    paddingHorizontal: 10 + (item.level - 1) * 14,
                    backgroundColor:
                      (isPdf ? pdfPage === item.pageNumber : chapterIndex === item.chapterIndex)
                        ? c.well
                        : "transparent",
                    borderRadius: 7,
                  }}
                >
                  <Text style={{ fontFamily: "Body", fontSize: 14, color: c.ink }}>{item.title}</Text>
                </Pressable>
              ))}
              {bookmarks.length > 0 && (
                <>
                  <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta, marginTop: 10 }}>BOOKMARKS ({bookmarks.length})</Text>
                  {bookmarks.map((bm) => (
                    <Pressable
                      key={bm.id}
                      onPress={() => {
                        setTocOpen(false);
                        const parsed = parseEpubCfi(bm.location_value);
                        if (isPdf && bm.page_number) jumpExploratory(0, 0, bm.page_number, bm.label || `Page ${bm.page_number}`);
                        else if (parsed) jumpExploratory(parsed.chapterIndex, parsed.charOffset, 1, bm.label || "Bookmark");
                      }}
                      style={{ padding: 9, backgroundColor: c.well, borderRadius: 7 }}
                    >
                      <Text style={{ color: c.ink, fontSize: 13 }}>{bm.label || "Bookmark"} · {bm.chapter_title || `Page ${bm.page_number || 1}`}</Text>
                    </Pressable>
                  ))}
                </>
              )}
            </ScrollView>
          </View>
        </View>
      </Modal>

      {/* Search Within Book Modal */}
      <Modal visible={searchOpen} transparent animationType="fade" onRequestClose={() => setSearchOpen(false)}>
        <View style={{ flex: 1, backgroundColor: "#00000075", justifyContent: "center", padding: 16 }}>
          <View style={{ backgroundColor: c.paper, borderRadius: 14, padding: 18, maxHeight: "85%", maxWidth: 560, width: "100%", alignSelf: "center", gap: 10 }}>
            <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center" }}>
              <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>Search Within Book</Text>
              <Pressable onPress={() => setSearchOpen(false)}><Text style={{ color: c.meta, fontSize: 16 }}>✕</Text></Pressable>
            </View>
            <View style={{ flexDirection: "row", gap: 8 }}>
              <TextInput
                value={searchQuery}
                onChangeText={setSearchQuery}
                onSubmitEditing={() => void runSearch()}
                placeholder="Search passages, names, or phrases…"
                placeholderTextColor={c.meta}
                style={{ flex: 1, backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 8, padding: 10, color: c.ink }}
              />
              <Pressable
                onPress={() => void runSearch()}
                style={{ backgroundColor: c.accent, paddingHorizontal: 14, justifyContent: "center", borderRadius: 8 }}
              >
                <Text style={{ color: "#fff" }}>Search</Text>
              </Pressable>
            </View>
            {searchBusy && <ActivityIndicator color={c.brass} />}
            {!!searchNotice && <Text style={{ color: c.body, fontSize: 13 }}>{searchNotice}</Text>}
            <ScrollView contentContainerStyle={{ gap: 8 }}>
              {searchMatches.map((m, i) => (
                <Pressable
                  key={i}
                  onPress={() => {
                    setSearchOpen(false);
                    setEmphasizedTerm(searchQuery.trim());
                    const parsed = parseEpubCfi(m.locationValue);
                    if (isPdf) jumpExploratory(0, 0, m.pageNumber, `Page ${m.pageNumber}`);
                    else jumpExploratory(m.chapterIndex, parsed?.charOffset || 0, 1, m.chapterTitle);
                  }}
                  style={{ padding: 10, backgroundColor: c.well, borderRadius: 8, gap: 3 }}
                >
                  <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
                    {m.chapterTitle} · {m.matchCount} match{m.matchCount === 1 ? "" : "es"}
                  </Text>
                  <Text style={{ fontFamily: "Body", fontSize: 13, color: c.ink }}>{m.snippet}</Text>
                </Pressable>
              ))}
            </ScrollView>
          </View>
        </View>
      </Modal>

      {/* PDF Text Layer & Selection Sheet */}
      <Modal visible={showPdfTextSheet} transparent animationType="slide" onRequestClose={() => setShowPdfTextSheet(false)}>
        <View style={{ flex: 1, backgroundColor: "#00000075", justifyContent: "flex-end" }}>
          <View style={{ backgroundColor: c.paper, borderTopLeftRadius: 16, borderTopRightRadius: 16, padding: 18, maxHeight: "75%", gap: 10 }}>
            <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center" }}>
              <Text style={{ fontFamily: "Title", fontSize: 20, color: c.ink }}>Page {pdfPage} Text Layer</Text>
              <Pressable onPress={() => setShowPdfTextSheet(false)}><Text style={{ color: c.meta }}>✕</Text></Pressable>
            </View>
            <ScrollView>
              {pdfHasTextLayer ? (
                <Text selectable style={{ fontFamily: "Body", fontSize: 15, lineHeight: 22, color: c.ink }}>
                  {pdfPageText}
                </Text>
              ) : (
                <Text style={{ color: c.meta, fontSize: 14 }}>
                  This PDF page is an image-only scan without an embedded text layer. Search and text selection require a text layer or approved OCR.
                </Text>
              )}
            </ScrollView>
            {pdfHasTextLayer && !!pdfPageText && (
              <Pressable
                onPress={() => {
                  const snippet = pdfPageText.slice(0, 220).trim();
                  setShowPdfTextSheet(false);
                  setSelectionState({ text: snippet, paragraphOffset: 0 });
                }}
                style={{ backgroundColor: c.accent, padding: 11, borderRadius: 8 }}
              >
                <Text style={{ color: "#fff", textAlign: "center" }}>Highlight / Annotate Page Passage</Text>
              </Pressable>
            )}
          </View>
        </View>
      </Modal>

      {/* Password-Protected PDF Unlock Modal */}
      <Modal visible={passwordModal} transparent animationType="fade" onRequestClose={onExit}>
        <View style={{ flex: 1, backgroundColor: "#00000088", justifyContent: "center", padding: 20 }}>
          <View style={{ backgroundColor: c.paper, borderRadius: 14, padding: 18, maxWidth: 420, width: "100%", alignSelf: "center", gap: 12 }}>
            <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>Password-Protected PDF</Text>
            <Text style={{ fontFamily: "Body", fontSize: 14, color: c.body }}>
              Enter the password to unlock “{book.title}”. Your password is kept in memory only for this reading session.
            </Text>
            <TextInput
              secureTextEntry
              value={passwordInput}
              onChangeText={setPasswordInput}
              placeholder="Document password"
              placeholderTextColor={c.meta}
              style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 8, padding: 11, color: c.ink }}
            />
            <View style={{ flexDirection: "row", gap: 8 }}>
              <Pressable
                onPress={() => {
                  setPdfPassword(passwordInput);
                  setPasswordModal(false);
                  void loadDocumentAndPosition(passwordInput);
                }}
                style={{ backgroundColor: c.accent, paddingHorizontal: 15, paddingVertical: 10, borderRadius: 8 }}
              >
                <Text style={{ color: "#fff" }}>Unlock PDF</Text>
              </Pressable>
              <Pressable
                onPress={() => { setPasswordModal(false); onExit(); }}
                style={{ backgroundColor: c.well, paddingHorizontal: 15, paddingVertical: 10, borderRadius: 8 }}
              >
                <Text style={{ color: c.ink }}>Cancel</Text>
              </Pressable>
            </View>
          </View>
        </View>
      </Modal>

      {/* AI Reading Assistant Sheet */}
      <AiAssistantSheet
        visible={aiOpen}
        dark={dark}
        token={token}
        bookId={book.id}
        bookTitle={book.title}
        bookFileId={file.id}
        boundaryChapter={chapterIndex}
        boundaryPage={isPdf ? pdfPage : sliceIndex + 1}
        initialSelectedText={aiSelectedPassage}
        consentGranted={prefs.aiConsentGranted}
        onGrantConsent={() => onUpdatePrefs({ ...prefs, aiConsentGranted: true })}
        onClose={() => setAiOpen(false)}
        onSavedNote={loadJournalEntries}
        documentPassword={pdfPassword}
      />
    </View>
  );
}
