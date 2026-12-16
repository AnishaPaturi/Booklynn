import React, { useEffect, useMemo, useRef, useState } from "react";
import { AmbientMixer } from "../adapters/audioService";
import { exportElementPngViaCanvas, openPrintablePdfView } from "../adapters/exportAdapter";
import {
  ClayCard,
  EmptySanctuaryState,
  SectionHeader,
  StarRatingDisplay,
  WaxSealBadge,
} from "../components/ClayUI";
import { parseEbookBuffer } from "../core/ebookParser";
import { HIGHLIGHT_COLORS, READER_APPEARANCES } from "../design/tokens";
import type { HighlightRecord, IllustratedReviewRecord, ReaderPreferences } from "../models/types";
import { useBooklynn } from "../state/BooklynnContext";
import { SanctuaryCanvas3D } from "../three/SanctuaryCanvas3D";

const sharedAmbientMixer = new AmbientMixer();

export const PhaseDScreens: React.FC = () => {
  const { currentScreen, state, selectedBookId, navigate, mutateState, dark, showToast } = useBooklynn();

  const activeBooks = useMemo(
    () => state.books.filter((b) => b.readingStatus !== "REMOVED" && !b.removedAt),
    [state.books]
  );

  // Screen 25 — Reading Hub
  if (currentScreen === 25) {
    const readingNow = activeBooks.filter((b) => b.readingStatus === "CURRENTLY_READING");
    const withFiles = activeBooks.filter((b) => b.attachments.some((a) => ["EPUB", "PDF", "TXT"].includes(a.format)));

    const handleQuickImport = async (e: React.ChangeEvent<HTMLInputElement>) => {
      const f = e.target.files?.[0];
      if (!f) return;
      try {
        const buf = await f.arrayBuffer();
        const parsed = await parseEbookBuffer(f.name, buf);
        const newId = `book-hub-${Date.now()}`;
        mutateState((p) => ({
          ...p,
          books: [
            {
              ...p.books[0],
              id: newId,
              workId: newId,
              editionId: `${newId}-ed`,
              ownerId: p.user.id,
              recordOrigin: "user",
              title: parsed.title,
              author: parsed.author,
              isbn: parsed.isbn,
              language: parsed.language,
              synopsis: parsed.description || "Imported ebook.",
              totalPages: parsed.totalPagesEstimate,
              currentPage: 0,
              progressPercent: 0,
              readingStatus: "CURRENTLY_READING",
              attachments: [
                {
                  id: `att-${Date.now()}`,
                  format: parsed.format,
                  fileName: f.name,
                  fileSizeBytes: f.size,
                  sha256: `hub-${f.size}`,
                  storagePolicy: "local_only",
                  pageCount: parsed.totalPagesEstimate,
                  chapters: parsed.chapters,
                  addedAt: new Date().toISOString(),
                },
              ],
              cycles: [],
              createdAt: new Date().toISOString(),
              updatedAt: new Date().toISOString(),
            },
            ...p.books,
          ],
        }));
        showToast(`Imported "${parsed.title}" (${parsed.chapters.length} chapters)`);
        navigate(26, { bookId: newId });
      } catch (err) {
        showToast(err instanceof Error ? err.message : "Could not import ebook.");
      }
    };

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Reading Hub"
          subtitle="Continue reading, imported EPUB/PDF/TXT editions & bookmarks"
          screenNumber={25}
          right={
            <>
              <label className="clay-btn clay-btn-primary" style={{ cursor: "pointer" }}>
                Import EPUB / PDF / TXT
                <input type="file" accept=".epub,.pdf,.txt" hidden onChange={handleQuickImport} />
              </label>
              <button type="button" className="clay-btn" onClick={() => navigate(64)}>Scan Folder</button>
              <button type="button" className="clay-btn" onClick={() => navigate(29)}>Focus Session</button>
            </>
          }
        />

        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(280px, 1fr))", gap: 16 }}>
          <ClayCard>
            <h3 className="font-serif" style={{ margin: "0 0 12px" }}>Continue Reading</h3>
            {readingNow.length === 0 ? (
              <p style={{ color: "var(--text-meta)" }}>Start a book from your library or import an EPUB.</p>
            ) : (
              readingNow.map((b) => (
                <div key={b.id} className="clay-recessed" style={{ padding: 14, display: "grid", gap: 8, marginBottom: 10 }}>
                  <strong>{b.title}</strong>
                  <div style={{ fontSize: 13, color: "var(--text-meta)" }}>
                    {b.author} · Page {b.currentPage}/{b.totalPages} ({b.progressPercent}%)
                  </div>
                  <div style={{ display: "flex", gap: 8 }}>
                    <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(26, { bookId: b.id })}>Open Reader</button>
                    <button type="button" className="clay-btn" onClick={() => navigate(27)}>Customize</button>
                  </div>
                </div>
              ))
            )}
          </ClayCard>

          <ClayCard>
            <h3 className="font-serif" style={{ margin: "0 0 12px" }}>Readable Digital Files ({withFiles.length})</h3>
            {withFiles.map((b) => (
              <div key={b.id} className="clay-recessed" style={{ padding: 12, display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 8 }}>
                <div>
                  <strong>{b.title}</strong>
                  <div style={{ fontSize: 12, color: "var(--text-meta)" }}>
                    {b.attachments.map((a) => a.format).join(", ")}
                  </div>
                </div>
                <button type="button" className="clay-btn" onClick={() => navigate(26, { bookId: b.id })}>Read</button>
              </div>
            ))}
          </ClayCard>
        </div>

        <ClayCard>
          <div style={{ display: "flex", justifyContent: "space-between", marginBottom: 10 }}>
            <h3 className="font-serif" style={{ margin: 0 }}>Recent Bookmarks & Highlights</h3>
            <button type="button" className="clay-chip" onClick={() => navigate(28)}>Open Unified Journal</button>
          </div>
          <div style={{ display: "grid", gap: 8 }}>
            {state.bookmarks.slice(0, 3).map((bm) => (
              <div key={bm.id} className="clay-recessed" style={{ padding: 10, fontSize: 13 }}>
                <strong>{bm.label}</strong> · {bm.chapterTitle} {bm.pageNumber ? `(p. ${bm.pageNumber})` : ""}
              </div>
            ))}
          </div>
        </ClayCard>
      </div>
    );
  }

  // Screen 26 — Hybrid Reader (Conventional + Immersive 3D + Page Curl + Highlights)
  if (currentScreen === 26) {
    const book = activeBooks.find((b) => b.id === selectedBookId) || activeBooks[0];
    if (!book) return <EmptySanctuaryState title="Every library begins with a story." actionLabel="Open Reading Hub" onAction={() => navigate(25)} />;

    const ebookAttachment = book.attachments.find((a) => a.chapters && a.chapters.length > 0);
    const chapters = ebookAttachment?.chapters || [
      {
        index: 0,
        id: "fallback-ch",
        title: "Chapter I · Opening Pages",
        href: "ch1.xhtml",
        startCharOffset: 0,
        wordCount: 55,
        text: `${book.title} by ${book.author}.\n\n${book.synopsis}\n\nAttach a DRM-free EPUB, PDF, or TXT file in Reading Hub to read the complete extracted text here with full highlights, bookmarks, and Read-Along synchronization.`,
      },
    ];

    const [chapterIdx, setChapterIdx] = useState(Math.min(chapters.length - 1, book.currentChapterIndex || 0));
    const [mode, setMode] = useState<"conventional" | "immersive">(state.readerPrefs.mode);
    const [curl, setCurl] = useState(0);
    const [showToc, setShowToc] = useState(false);
    const [searchTerm, setSearchTerm] = useState("");
    const [selectedQuote, setSelectedQuote] = useState("");
    const [highlightColor, setHighlightColor] = useState<HighlightRecord["colorKey"]>("yellow");
    const [companionNote, setCompanionNote] = useState("");
    const [focusMode, setFocusMode] = useState(false);

    const activeChapter = chapters[chapterIdx] || chapters[0];
    const appearance = READER_APPEARANCES[state.readerPrefs.appearance] || READER_APPEARANCES.warm_parchment;

    const commitChapterTurn = (nextIdx: number) => {
      if (nextIdx < 0 || nextIdx >= chapters.length) return;
      if (!state.accountPrefs.reducedMotion && mode === "immersive") {
        setCurl(0.85);
        setTimeout(() => setCurl(0), 380);
      }
      setChapterIdx(nextIdx);
      const pct = Math.round(((nextIdx + 1) / chapters.length) * 100);
      const pageEst = Math.max(1, Math.round((pct / 100) * book.totalPages));
      mutateState((p) => ({
        ...p,
        books: p.books.map((b) =>
          b.id === book.id
            ? { ...b, currentChapterIndex: nextIdx, currentPage: pageEst, progressPercent: pct, updatedAt: new Date().toISOString() }
            : b
        ),
      }));
    };

    const addBookmarkHere = () => {
      mutateState((p) => ({
        ...p,
        bookmarks: [
          {
            id: `bm-${Date.now()}`,
            bookId: book.id,
            cycleId: book.currentCycleId,
            chapterIndex: chapterIdx,
            chapterTitle: activeChapter.title,
            pageNumber: book.currentPage || 1,
            label: `Bookmark · ${activeChapter.title}`,
            createdAt: new Date().toISOString(),
          },
          ...p.bookmarks,
        ],
      }));
      showToast("Bookmark saved to Unified Journal.");
    };

    const saveHighlight = () => {
      const text = selectedQuote.trim() || activeChapter.text.split("\n")[0]?.slice(0, 140) || "";
      if (!text) return;
      mutateState((p) => ({
        ...p,
        highlights: [
          {
            id: `hl-${Date.now()}`,
            bookId: book.id,
            cycleId: book.currentCycleId,
            colorKey: highlightColor,
            quoteText: text,
            chapterTitle: activeChapter.title,
            pageNumber: book.currentPage || 1,
            createdAt: new Date().toISOString(),
          },
          ...p.highlights,
        ],
      }));
      showToast("Highlight saved to Unified Journal.");
      setSelectedQuote("");
    };

    return (
      <div style={{ display: "grid", gap: 14 }}>
        {!focusMode && (
          <SectionHeader
            title={book.title}
            subtitle={`${activeChapter.title} · ${book.progressPercent}%`}
            screenNumber={26}
            right={
              <>
                <button
                  type="button"
                  className={`clay-btn ${mode === "immersive" ? "clay-btn-brass" : ""}`}
                  onClick={() => setMode(mode === "conventional" ? "immersive" : "conventional")}
                >
                  {mode === "conventional" ? "Switch to Immersive 3D" : "Flatten to Conventional"}
                </button>
                <button type="button" className="clay-btn" onClick={() => setShowToc(!showToc)}>Contents</button>
                <button type="button" className="clay-btn" onClick={addBookmarkHere}>Bookmark</button>
                <button type="button" className="clay-btn" onClick={() => navigate(27)}>Appearance</button>
                <button type="button" className="clay-btn" onClick={() => navigate(36, { bookId: book.id })}>Read Along</button>
                <button type="button" className="clay-btn" onClick={() => navigate(32, { bookId: book.id })}>Listen Instead</button>
                <button type="button" className="clay-btn" onClick={() => setFocusMode(true)}>Focus Mode</button>
              </>
            }
          />
        )}

        {focusMode && (
          <div style={{ display: "flex", justifyContent: "flex-end" }}>
            <button type="button" className="clay-btn" onClick={() => setFocusMode(false)}>Exit Focus Mode</button>
          </div>
        )}

        {showToc && (
          <ClayCard>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 8 }}>
              <strong>Chapters ({chapters.length})</strong>
              <input
                className="clay-input"
                style={{ width: 220 }}
                placeholder="Search in book…"
                value={searchTerm}
                onChange={(e) => setSearchTerm(e.target.value)}
              />
            </div>
            <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
              {chapters
                .filter((ch) => !searchTerm.trim() || ch.text.toLowerCase().includes(searchTerm.toLowerCase()) || ch.title.toLowerCase().includes(searchTerm.toLowerCase()))
                .map((ch) => (
                  <button
                    key={ch.id}
                    type="button"
                    className={`clay-chip ${ch.index === chapterIdx ? "active" : ""}`}
                    onClick={() => {
                      commitChapterTurn(ch.index);
                      setShowToc(false);
                    }}
                  >
                    {ch.title}
                  </button>
                ))}
            </div>
          </ClayCard>
        )}

        {mode === "immersive" && (
          <ClayCard>
            <SanctuaryCanvas3D
              mode="immersive_open_book"
              books={state.books}
              selectedBook={book}
              sanctuary={state.sanctuary}
              pageCurlProgress={curl}
              dark={dark}
              height={260}
            />
            <div style={{ display: "flex", alignItems: "center", gap: 10, marginTop: 10 }}>
              <span style={{ fontSize: 12 }}>Interactive Page Curl:</span>
              <input
                type="range"
                min={0}
                max={1}
                step={0.02}
                value={curl}
                onChange={(e) => setCurl(Number(e.target.value))}
                onMouseUp={() => {
                  if (curl > 0.65 && chapterIdx < chapters.length - 1) commitChapterTurn(chapterIdx + 1);
                  setCurl(0);
                }}
                style={{ flex: 1 }}
              />
            </div>
          </ClayCard>
        )}

        {/* Accessible Crisp Reading Surface */}
        <div
          style={{
            background: appearance.bg,
            color: appearance.text,
            padding: `${state.readerPrefs.margins}px`,
            borderRadius: 24,
            border: "1px solid var(--border-clay)",
            boxShadow: "var(--shadow-clay)",
            fontFamily: state.readerPrefs.fontFamily,
            fontSize: state.readerPrefs.fontSize,
            fontWeight: state.readerPrefs.fontWeight,
            lineHeight: state.readerPrefs.lineSpacing,
            letterSpacing: `${state.readerPrefs.letterSpacing}px`,
            textAlign: state.readerPrefs.textAlign,
          }}
          onMouseUp={() => {
            const sel = window.getSelection()?.toString().trim();
            if (sel) setSelectedQuote(sel);
          }}
        >
          <div style={{ fontSize: 12, color: appearance.meta, marginBottom: 14, fontFamily: "var(--font-mono)" }}>
            {activeChapter.title}
          </div>
          {activeChapter.text.split("\n\n").map((para, idx) => (
            <p
              key={idx}
              style={{
                marginTop: 0,
                marginBottom: state.readerPrefs.paragraphSpacing,
                textIndent: state.readerPrefs.paragraphIndent && idx > 0 ? "1.6em" : 0,
              }}
            >
              {para}
            </p>
          ))}
        </div>

        {/* Page Turn & Selection Toolbar */}
        <ClayCard style={{ display: "grid", gap: 12 }}>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 8 }}>
            <button type="button" className="clay-btn" disabled={chapterIdx === 0} onClick={() => commitChapterTurn(chapterIdx - 1)}>
              ← Previous Page / Chapter
            </button>
            <span className="font-mono-meta" style={{ fontSize: 13 }}>
              Section {chapterIdx + 1} / {chapters.length}
            </span>
            {chapterIdx < chapters.length - 1 ? (
              <button type="button" className="clay-btn clay-btn-primary" onClick={() => commitChapterTurn(chapterIdx + 1)}>
                Next Page / Chapter →
              </button>
            ) : (
              <button type="button" className="clay-btn clay-btn-brass" onClick={() => navigate(29, { bookId: book.id })}>
                Final Page · Complete Book?
              </button>
            )}
          </div>

          <div className="clay-recessed" style={{ padding: 12, display: "flex", gap: 8, flexWrap: "wrap", alignItems: "center" }}>
            <input
              className="clay-input"
              style={{ flex: 1, minWidth: 200 }}
              placeholder="Select text above or enter quote to highlight…"
              value={selectedQuote}
              onChange={(e) => setSelectedQuote(e.target.value)}
            />
            <select
              className="clay-input"
              style={{ width: "auto" }}
              value={highlightColor}
              onChange={(e) => setHighlightColor(e.target.value as HighlightRecord["colorKey"])}
            >
              {HIGHLIGHT_COLORS.map((hc) => (
                <option key={hc.key} value={hc.key}>{state.readerPrefs.highlightLabels[hc.key] || hc.defaultLabel}</option>
              ))}
            </select>
            <button type="button" className="clay-btn clay-btn-primary" onClick={saveHighlight}>Save Highlight</button>
            <button
              type="button"
              className="clay-btn"
              onClick={() =>
                setCompanionNote(
                  `Spoiler-safe explanation (up to Ch. ${chapterIdx + 1}): This passage deepens the central tension around "${book.title}" without revealing later chapters.`
                )
              }
            >
              Ask AI Companion
            </button>
            <button type="button" className="clay-btn" onClick={() => navigate(66, { bookId: book.id })}>Dictate Note</button>
          </div>
          {companionNote && <div className="clay-recessed" style={{ padding: 12, fontSize: 13 }}>{companionNote}</div>}
        </ClayCard>
      </div>
    );
  }

  // Screen 27 — Reader Customization & Ambient Audio
  if (currentScreen === 27) {
    const rp = state.readerPrefs;
    const updateRp = (patch: Partial<ReaderPreferences>) =>
      mutateState((p) => ({ ...p, readerPrefs: { ...p.readerPrefs, ...patch } }));

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Reader & Environment Customization"
          subtitle="Typography, 6 paper appearances, 3D desk & live Web Audio soundscapes"
          screenNumber={27}
          right={
            <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(26)}>
              Return to Reader
            </button>
          }
        />

        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(300px, 1fr))", gap: 16 }}>
          <ClayCard style={{ display: "grid", gap: 12 }}>
            <h3 className="font-serif" style={{ margin: 0 }}>Typography</h3>
            <select className="clay-input" value={rp.fontFamily} onChange={(e) => updateRp({ fontFamily: e.target.value as ReaderPreferences["fontFamily"] })}>
              <option value="Newsreader">Newsreader</option>
              <option value="Literata">Literata</option>
              <option value="EB Garamond">EB Garamond</option>
              <option value="Lora">Lora</option>
              <option value="Inter">Inter</option>
              <option value="OpenDyslexic">OpenDyslexic</option>
            </select>
            <label style={{ fontSize: 13 }}>Font Size ({rp.fontSize}px)<input type="range" min={14} max={28} value={rp.fontSize} onChange={(e) => updateRp({ fontSize: Number(e.target.value) })} style={{ width: "100%" }} /></label>
            <label style={{ fontSize: 13 }}>Line Spacing ({rp.lineSpacing.toFixed(2)})<input type="range" min={1.2} max={2.2} step={0.05} value={rp.lineSpacing} onChange={(e) => updateRp({ lineSpacing: Number(e.target.value) })} style={{ width: "100%" }} /></label>
            <label style={{ fontSize: 13 }}>Margins ({rp.margins}px)<input type="range" min={14} max={48} value={rp.margins} onChange={(e) => updateRp({ margins: Number(e.target.value) })} style={{ width: "100%" }} /></label>
          </ClayCard>

          <ClayCard style={{ display: "grid", gap: 12 }}>
            <h3 className="font-serif" style={{ margin: 0 }}>Paper Appearances & Ambient Audio</h3>
            <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
              {Object.values(READER_APPEARANCES).map((ap) => (
                <button
                  key={ap.id}
                  type="button"
                  className={`clay-chip ${rp.appearance === ap.id ? "active" : ""}`}
                  style={{ background: rp.appearance === ap.id ? "var(--oxblood)" : ap.bg, color: rp.appearance === ap.id ? "#FBF8F3" : ap.text }}
                  onClick={() => updateRp({ appearance: ap.id as ReaderPreferences["appearance"] })}
                >
                  {ap.label}
                </button>
              ))}
            </div>
            <div style={{ fontWeight: 600, fontSize: 13, marginTop: 6 }}>Ambient Soundscape</div>
            <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
              {(["silence", "rain", "fireplace", "forest", "wind", "cafe"] as const).map((snd) => (
                <button
                  key={snd}
                  type="button"
                  className={`clay-chip ${rp.ambientSound === snd ? "active" : ""}`}
                  onClick={() => {
                    updateRp({ ambientSound: snd });
                    sharedAmbientMixer.setSound(snd, rp.ambientVolume);
                  }}
                >
                  {snd}
                </button>
              ))}
            </div>
            <label style={{ fontSize: 13 }}>
              Ambient Volume ({rp.ambientVolume}%)
              <input
                type="range"
                min={0}
                max={100}
                value={rp.ambientVolume}
                onChange={(e) => {
                  const v = Number(e.target.value);
                  updateRp({ ambientVolume: v });
                  sharedAmbientMixer.setSound(rp.ambientSound, v);
                }}
                style={{ width: "100%" }}
              />
            </label>
          </ClayCard>
        </div>
      </div>
    );
  }

  // Screen 28 — Unified Journal + AI Illustrated Book Review Studio
  if (currentScreen === 28) {
    const book = activeBooks.find((b) => b.id === selectedBookId) || activeBooks[0];
    const [tab, setTab] = useState<"journal" | "review_studio">("journal");
    const [newNoteTitle, setNewNoteTitle] = useState("");
    const [newNoteBody, setNewNoteBody] = useState("");
    const [reviewEditCmd, setReviewEditCmd] = useState("");

    const existingReview = state.reviews.find((r) => r.bookId === book?.id);
    const [reviewDraft, setReviewDraft] = useState<IllustratedReviewRecord | null>(() => existingReview || null);

    const generateIllustratedReview = () => {
      if (!book) return;
      const isFW = /fourth wing/i.test(book.title);
      const isTLH = /love hypothesis/i.test(book.title);
      const isACOMAF = /mist and fury/i.test(book.title);
      const isGOF = /god of fury/i.test(book.title);

      const theme = isTLH
        ? { id: "love_hypothesis", p: "#487B9C", s: "#D6899D", paper: "graph" as const, motifs: ["Beakers", "Coffee Cups", "Lab Notes"] }
        : isACOMAF
          ? { id: "acomaf", p: "#1D324A", s: "#B8C4D4", paper: "midnight_star" as const, motifs: ["Stars", "Mountains", "Silver Ribbons"] }
          : isGOF
            ? { id: "god_of_fury", p: "#6B2D25", s: "#2A2426", paper: "cream" as const, motifs: ["Brush Strokes", "Charcoal", "Wax Seals"] }
            : { id: "fourth_wing", p: "#C29B47", s: "#241812", paper: "torn_parchment" as const, motifs: ["Dragons", "Parchment", "Gold Foil"] };

      const bookHighlights = state.highlights.filter((h) => h.bookId === book.id);
      const bookTranscript = state.transcriptions.find((t) => t.bookId === book.id);

      const draft: IllustratedReviewRecord = {
        id: `rev-${book.id}-${Date.now()}`,
        bookId: book.id,
        cycleId: book.currentCycleId,
        themeId: theme.id,
        palettePrimary: theme.p,
        paletteSecondary: theme.s,
        paperStyle: theme.paper,
        motifs: theme.motifs,
        headline: `${book.title} — Reading Memory`,
        overview: book.synopsis,
        whatILoved: book.personalReview || "A story worth keeping on the permanent showcase.",
        myReview: bookTranscript
          ? `From your voice reflection: "${bookTranscript.currentEditedText}"`
          : book.personalReview || "Completed and preserved in my personal reading journal.",
        favouriteMoments: bookHighlights[0]?.quoteText || book.sampleQuote || "Unforgettable chapter turns.",
        characterReflections: `Reflections from Cycle #${book.cycles.length || 1}.`,
        whoShouldRead: `Readers who enjoy ${book.genres.join(", ")}.`,
        finalThoughts: `${book.rating > 0 ? `Rated ${book.rating}★.` : "Saved to Reading Memories."}`,
        featuredQuote: bookHighlights[0]?.quoteText || book.sampleQuote || book.synopsis.slice(0, 100),
        recommended: book.rating >= 4,
        rating: book.rating || 4.5,
        readingDatesLabel: `${book.startedAt || "2026"} – ${book.completedAt || "Present"}`,
        version: (reviewDraft?.version || 0) + 1,
        createdAt: new Date().toISOString(),
        updatedAt: new Date().toISOString(),
      };
      setReviewDraft(draft);
      setTab("review_studio");
    };

    const applyReviewAiEdit = () => {
      if (!reviewDraft || !reviewEditCmd.trim()) return;
      const lower = reviewEditCmd.toLowerCase();
      let next = { ...reviewDraft, version: reviewDraft.version + 1, updatedAt: new Date().toISOString() };
      if (/romantic/.test(lower)) {
        next.palettePrimary = "#C58F7C";
        next.motifs = [...new Set([...next.motifs, "Pressed Roses", "Calligraphy"])];
      }
      if (/dragon/.test(lower)) {
        next.motifs = [...new Set([...next.motifs, "Gold Dragon Crest"])];
      }
      if (/transcript|voice/.test(lower)) {
        const latest = state.transcriptions[0];
        if (latest) next.myReview = `Voice reflection: "${latest.currentEditedText}"`;
      }
      if (/shorter/.test(lower)) {
        next.overview = next.overview.slice(0, 95) + "…";
        next.myReview = next.myReview.slice(0, 120);
      }
      setReviewDraft(next);
      setReviewEditCmd("");
      showToast("Updated illustrated review layout.");
    };

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Unified Reading Journal"
          subtitle="Bookmarks, highlights, annotations, voice transcripts & AI illustrated reviews"
          screenNumber={28}
          right={
            <div style={{ display: "flex", gap: 8 }}>
              <button type="button" className={`clay-chip ${tab === "journal" ? "active" : ""}`} onClick={() => setTab("journal")}>
                Journal Entries
              </button>
              <button type="button" className={`clay-chip ${tab === "review_studio" ? "active" : ""}`} onClick={() => setTab("review_studio")}>
                Illustrated Review Studio
              </button>
            </div>
          }
        />

        {tab === "journal" ? (
          <div style={{ display: "grid", gap: 16 }}>
            <ClayCard style={{ display: "grid", gap: 10 }}>
              <h3 className="font-serif" style={{ margin: 0 }}>New Journal Note ({book?.title || "Standalone"})</h3>
              <input className="clay-input" placeholder="Note heading" value={newNoteTitle} onChange={(e) => setNewNoteTitle(e.target.value)} />
              <textarea className="clay-input" rows={3} placeholder="Write your reflection…" value={newNoteBody} onChange={(e) => setNewNoteBody(e.target.value)} />
              <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                <button
                  type="button"
                  className="clay-btn clay-btn-primary"
                  onClick={() => {
                    if (!newNoteBody.trim()) return;
                    mutateState((p) => ({
                      ...p,
                      notes: [
                        {
                          id: `note-${Date.now()}`,
                          bookId: book?.id,
                          title: newNoteTitle.trim() || "Reading Reflection",
                          body: newNoteBody.trim(),
                          tags: ["Journal"],
                          createdAt: new Date().toISOString(),
                          updatedAt: new Date().toISOString(),
                        },
                        ...p.notes,
                      ],
                    }));
                    setNewNoteTitle("");
                    setNewNoteBody("");
                    showToast("Saved to Unified Journal.");
                  }}
                >
                  Save Note
                </button>
                <button type="button" className="clay-btn" onClick={() => navigate(66)}>Dictate Voice Note</button>
                <button type="button" className="clay-btn clay-btn-brass" onClick={generateIllustratedReview}>
                  Create My Illustrated Review
                </button>
              </div>
            </ClayCard>

            <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(260px, 1fr))", gap: 14 }}>
              <ClayCard>
                <h3 className="font-serif" style={{ margin: "0 0 10px" }}>Highlights & Quotes ({state.highlights.length})</h3>
                {state.highlights.map((h) => (
                  <div key={h.id} className="clay-recessed" style={{ padding: 10, marginBottom: 8, borderLeft: `4px solid ${HIGHLIGHT_COLORS.find((c) => c.key === h.colorKey)?.hex || "#C29B47"}` }}>
                    <div className="font-italic-quote">“{h.quoteText}”</div>
                    <div style={{ fontSize: 11, color: "var(--text-meta)", marginTop: 4 }}>{h.chapterTitle}</div>
                  </div>
                ))}
              </ClayCard>

              <ClayCard>
                <h3 className="font-serif" style={{ margin: "0 0 10px" }}>Voice Transcripts ({state.transcriptions.length})</h3>
                {state.transcriptions.map((t) => (
                  <div key={t.documentId} className="clay-recessed" style={{ padding: 10, marginBottom: 8 }}>
                    <strong>{t.title}</strong>
                    <p style={{ fontSize: 13, margin: "4px 0" }}>{t.currentEditedText.slice(0, 120)}</p>
                    <button type="button" className="clay-chip" onClick={() => navigate(68, { transcriptionId: t.documentId })}>
                      Open in AI Audio Studio
                    </button>
                  </div>
                ))}
              </ClayCard>

              <ClayCard>
                <h3 className="font-serif" style={{ margin: "0 0 10px" }}>Notes ({state.notes.length})</h3>
                {state.notes.map((n) => (
                  <div key={n.id} className="clay-recessed" style={{ padding: 10, marginBottom: 8 }}>
                    <strong>{n.title}</strong>
                    <p style={{ fontSize: 13, margin: "4px 0 0" }}>{n.body}</p>
                  </div>
                ))}
              </ClayCard>
            </div>
          </div>
        ) : (
          <div style={{ display: "grid", gap: 16 }}>
            {!reviewDraft ? (
              <EmptySanctuaryState title="Craft an artistic scrapbook page from your reading memories." actionLabel="Generate Illustrated Review" onAction={generateIllustratedReview} />
            ) : (
              <ClayCard
                feature
                style={{
                  background: reviewDraft.paperStyle === "midnight_star" ? "#162033" : "#FBF6EC",
                  color: reviewDraft.paperStyle === "midnight_star" ? "#EEF3FA" : "#241812",
                  border: `3px solid ${reviewDraft.palettePrimary}`,
                  backgroundImage:
                    reviewDraft.paperStyle === "graph"
                      ? "linear-gradient(rgba(72,123,156,0.1) 1px, transparent 1px), linear-gradient(90deg, rgba(72,123,156,0.1) 1px, transparent 1px)"
                      : undefined,
                  backgroundSize: reviewDraft.paperStyle === "graph" ? "24px 24px" : undefined,
                }}
              >
                <div style={{ display: "flex", justifyContent: "space-between", flexWrap: "wrap", gap: 12, marginBottom: 14 }}>
                  <div>
                    <div className="font-mono-meta" style={{ fontSize: 11, color: reviewDraft.palettePrimary }}>
                      ILLUSTRATED SCRAPBOOK REVIEW · v{reviewDraft.version} · {reviewDraft.readingDatesLabel}
                    </div>
                    <h2 className="font-serif" style={{ margin: "4px 0", fontSize: 28 }}>{reviewDraft.headline}</h2>
                    <StarRatingDisplay rating={reviewDraft.rating} />
                  </div>
                  <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
                    {reviewDraft.motifs.map((m) => (
                      <span key={m} className="clay-chip" style={{ background: reviewDraft.palettePrimary, color: "#FBF8F3" }}>{m}</span>
                    ))}
                  </div>
                </div>

                <blockquote className="font-italic-quote" style={{ borderLeft: `4px solid ${reviewDraft.palettePrimary}`, paddingLeft: 14, margin: "0 0 16px", fontSize: 18 }}>
                  “{reviewDraft.featuredQuote}”
                </blockquote>

                <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(230px, 1fr))", gap: 12 }}>
                  <label style={{ fontSize: 12 }}>
                    My Review
                    <textarea className="clay-input" rows={3} value={reviewDraft.myReview} onChange={(e) => setReviewDraft({ ...reviewDraft, myReview: e.target.value })} />
                  </label>
                  <label style={{ fontSize: 12 }}>
                    What I Loved
                    <textarea className="clay-input" rows={3} value={reviewDraft.whatILoved} onChange={(e) => setReviewDraft({ ...reviewDraft, whatILoved: e.target.value })} />
                  </label>
                  <label style={{ fontSize: 12 }}>
                    Character Reflections
                    <textarea className="clay-input" rows={3} value={reviewDraft.characterReflections} onChange={(e) => setReviewDraft({ ...reviewDraft, characterReflections: e.target.value })} />
                  </label>
                  <label style={{ fontSize: 12 }}>
                    Final Thoughts
                    <textarea className="clay-input" rows={3} value={reviewDraft.finalThoughts} onChange={(e) => setReviewDraft({ ...reviewDraft, finalThoughts: e.target.value })} />
                  </label>
                </div>

                <div style={{ display: "flex", gap: 8, marginTop: 14, flexWrap: "wrap" }}>
                  <input
                    className="clay-input"
                    style={{ flex: 1, minWidth: 220 }}
                    placeholder="AI Edit: e.g. Make this more romantic / Use my latest voice transcription / Make shorter"
                    value={reviewEditCmd}
                    onChange={(e) => setReviewEditCmd(e.target.value)}
                  />
                  <button type="button" className="clay-btn clay-btn-primary" onClick={applyReviewAiEdit}>AI Edit</button>
                  <button
                    type="button"
                    className="clay-btn clay-btn-forest"
                    onClick={() => {
                      mutateState((p) => ({
                        ...p,
                        reviews: [reviewDraft, ...p.reviews.filter((r) => r.id !== reviewDraft.id)],
                      }));
                      showToast("Illustrated review saved to Reading Memories!");
                    }}
                  >
                    Save
                  </button>
                  <button
                    type="button"
                    className="clay-btn"
                    onClick={() =>
                      exportElementPngViaCanvas(
                        (ctx, w, h) => {
                          ctx.fillStyle = "#FBF6EC";
                          ctx.fillRect(0, 0, w, h);
                          ctx.strokeStyle = reviewDraft.palettePrimary;
                          ctx.lineWidth = 10;
                          ctx.strokeRect(20, 20, w - 40, h - 40);
                          ctx.fillStyle = "#241812";
                          ctx.font = "bold 36px Georgia, serif";
                          ctx.fillText(reviewDraft.headline, 54, 96);
                          ctx.font = "italic 22px Georgia, serif";
                          ctx.fillText(`"${reviewDraft.featuredQuote.slice(0, 62)}"`, 54, 156);
                          ctx.font = "18px sans-serif";
                          ctx.fillText(reviewDraft.myReview.slice(0, 74), 54, 224);
                        },
                        960,
                        540,
                        `${reviewDraft.themeId}-review.png`
                      )
                    }
                  >
                    Export PNG
                  </button>
                  <button
                    type="button"
                    className="clay-btn"
                    onClick={() =>
                      openPrintablePdfView(
                        reviewDraft.headline,
                        `<h1>${reviewDraft.headline}</h1><p>${reviewDraft.readingDatesLabel} · ${reviewDraft.rating}★</p><blockquote>${reviewDraft.featuredQuote}</blockquote><p>${reviewDraft.myReview}</p><p>${reviewDraft.finalThoughts}</p>`
                      )
                    }
                  >
                    Export PDF / Print
                  </button>
                </div>
              </ClayCard>
            )}
          </div>
        )}
      </div>
    );
  }

  // Screen 29 — Reading Sessions & Focus Timer
  const targetBook = activeBooks.find((b) => b.id === selectedBookId) || activeBooks[0];
  const [presetMin, setPresetMin] = useState(25);
  const [remainingSec, setRemainingSec] = useState(25 * 60);
  const [running, setRunning] = useState(false);
  const [pagesLogged, setPagesLogged] = useState("12");
  const elapsedRef = useRef(0);

  useEffect(() => {
    if (!running) return;
    const id = setInterval(() => {
      elapsedRef.current += 1;
      setRemainingSec((r) => (r > 0 ? r - 1 : 0));
    }, 1000);
    return () => clearInterval(id);
  }, [running]);

  const finishSession = (markComplete = false) => {
    if (!targetBook) return;
    setRunning(false);
    const pagesDelta = Math.max(0, Number(pagesLogged || 0));
    const dur = Math.max(60, elapsedRef.current);
    const nextPage = Math.min(targetBook.totalPages, targetBook.currentPage + pagesDelta);
    const pct = targetBook.totalPages > 0 ? Math.round((nextPage / targetBook.totalPages) * 100) : 100;
    mutateState((p) => ({
      ...p,
      sessions: [
        {
          id: `sess-${Date.now()}`,
          bookId: targetBook.id,
          cycleId: targetBook.currentCycleId,
          kind: "reading",
          mode: state.readerPrefs.mode,
          startedAt: new Date(Date.now() - dur * 1000).toISOString(),
          endedAt: new Date().toISOString(),
          actualDurationSeconds: dur,
          contentDurationSeconds: dur,
          playbackSpeed: 1,
          pagesDelta,
          chaptersCompleted: 1,
          startLocation: `Page ${targetBook.currentPage}`,
          endLocation: `Page ${nextPage}`,
        },
        ...p.sessions,
      ],
      books: p.books.map((b) =>
        b.id === targetBook.id
          ? {
              ...b,
              currentPage: markComplete ? b.totalPages : nextPage,
              progressPercent: markComplete ? 100 : pct,
              readingStatus: markComplete ? "COMPLETED" : b.readingStatus,
              completedAt: markComplete ? new Date().toISOString().slice(0, 10) : b.completedAt,
            }
          : b
      ),
    }));
    elapsedRef.current = 0;
    showToast(markComplete ? `Completed "${targetBook.title}"!` : `Logged ${pagesDelta} pages in Reading Sessions.`);
  };

  const mm = String(Math.floor(remainingSec / 60)).padStart(2, "0");
  const ss = String(remainingSec % 60).padStart(2, "0");

  return (
    <div style={{ display: "grid", gap: 18 }}>
      <SectionHeader title="Reading Sessions & Focus Timer" subtitle="Active session tracking, focus countdown & completion wax seal" screenNumber={29} />
      <ClayCard feature style={{ textAlign: "center", display: "grid", gap: 14 }}>
        <div className="font-mono-meta" style={{ fontSize: 12, color: "var(--brass)" }}>
          ACTIVE BOOK: {targetBook?.title || "None"}
        </div>
        <div className="font-mono-meta" style={{ fontSize: 52, fontWeight: 600, color: "var(--text-heading)" }}>
          {mm}:{ss}
        </div>
        <div style={{ display: "flex", gap: 8, justifyContent: "center", flexWrap: "wrap" }}>
          {[15, 25, 45, 60].map((m) => (
            <button
              key={m}
              type="button"
              className={`clay-chip ${presetMin === m ? "active" : ""}`}
              onClick={() => {
                setPresetMin(m);
                setRemainingSec(m * 60);
              }}
            >
              {m} min
            </button>
          ))}
        </div>
        <div style={{ display: "flex", gap: 10, justifyContent: "center", flexWrap: "wrap" }}>
          <button type="button" className="clay-btn clay-btn-primary" onClick={() => setRunning(!running)}>
            {running ? "Pause" : "Start Focus Session"}
          </button>
          <button type="button" className="clay-btn" onClick={() => setRemainingSec((r) => r + 300)}>Extend +5m</button>
          <input className="clay-input" style={{ width: 95 }} type="number" min={0} value={pagesLogged} onChange={(e) => setPagesLogged(e.target.value)} />
          <button type="button" className="clay-btn clay-btn-forest" onClick={() => finishSession(false)}>End & Log Session</button>
          <button type="button" className="clay-btn clay-btn-brass" onClick={() => finishSession(true)}>
            <WaxSealBadge size={22} /> Mark Completed
          </button>
        </div>
      </ClayCard>
    </div>
  );
};
