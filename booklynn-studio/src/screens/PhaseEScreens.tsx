import React, { useEffect, useMemo, useRef, useState } from "react";
import { alignAudiobookToEbook, segmentDialogueForCast } from "../adapters/audioService";
import { ClayCard, EmptySanctuaryState, SectionHeader } from "../components/ClayUI";
import type { AudiobookTrack } from "../models/types";
import { useBooklynn } from "../state/BooklynnContext";
import { SanctuaryCanvas3D } from "../three/SanctuaryCanvas3D";

function fmtTime(sec: number): string {
  const s = Math.max(0, Math.floor(sec));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const rem = s % 60;
  return h > 0
    ? `${h}:${String(m).padStart(2, "0")}:${String(rem).padStart(2, "0")}`
    : `${m}:${String(rem).padStart(2, "0")}`;
}

export const PhaseEScreens: React.FC = () => {
  const {
    currentScreen,
    state,
    selectedBookId,
    navigate,
    mutateState,
    dark,
    audioPlayback,
    setAudioPlayback,
    showToast,
  } = useBooklynn();

  const activeBooks = useMemo(
    () => state.books.filter((b) => b.readingStatus !== "REMOVED" && !b.removedAt),
    [state.books]
  );

  // Screen 30 — Audiobook Hub
  if (currentScreen === 30) {
    const audioBooks = activeBooks.filter(
      (b) =>
        b.audioDurationSeconds > 0 ||
        b.attachments.some((a) => ["MP3", "M4B", "M4A", "OGG", "OPUS", "WAV", "FLAC", "AAC"].includes(a.format))
    );
    const narratedEbooks = activeBooks.filter((b) => b.attachments.some((a) => ["EPUB", "PDF", "TXT"].includes(a.format)));

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Audiobook Hub"
          subtitle="Continue listening, queued tracks, narrated ebooks & aligned playback"
          screenNumber={30}
          right={
            <>
              <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(31)}>Import Audiobook</button>
              <button type="button" className="clay-btn" onClick={() => navigate(64)}>Scan Folder</button>
              <button type="button" className="clay-btn clay-btn-brass" onClick={() => navigate(34)}>AI Full-Cast Narration</button>
            </>
          }
        />

        <ClayCard>
          <h3 className="font-serif" style={{ margin: "0 0 12px" }}>Your Audiobooks ({audioBooks.length})</h3>
          {audioBooks.length === 0 ? (
            <EmptySanctuaryState title="Capture your next story in sound." actionLabel="Import Audiobook" onAction={() => navigate(31)} />
          ) : (
            <div style={{ display: "grid", gap: 10 }}>
              {audioBooks.map((b) => (
                <div key={b.id} className="clay-recessed" style={{ padding: 14, display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 10 }}>
                  <div>
                    <strong>{b.title}</strong> · <span style={{ color: "var(--text-meta)" }}>{b.author}</span>
                    <div className="font-mono-meta" style={{ fontSize: 12, color: "var(--brass)" }}>
                      {fmtTime(b.audioPositionSeconds)} / {fmtTime(b.audioDurationSeconds)} · {b.progressPercent}%
                    </div>
                  </div>
                  <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                    <button
                      type="button"
                      className="clay-btn clay-btn-forest"
                      onClick={() => {
                        setAudioPlayback({
                          bookId: b.id,
                          playing: true,
                          trackIndex: 0,
                          positionSec: b.audioPositionSeconds,
                          speed: 1.0,
                          sleepTimerMinutes: null,
                        });
                        navigate(32, { bookId: b.id });
                      }}
                    >
                      Play / Continue
                    </button>
                    <button type="button" className="clay-btn" onClick={() => navigate(36, { bookId: b.id })}>Read Along</button>
                    <button type="button" className="clay-btn" onClick={() => navigate(33, { bookId: b.id })}>Chapters</button>
                    <button type="button" className="clay-btn" onClick={() => navigate(26, { bookId: b.id })}>Read Instead</button>
                  </div>
                </div>
              ))}
            </div>
          )}
        </ClayCard>

        <ClayCard>
          <h3 className="font-serif" style={{ margin: "0 0 12px" }}>Narrated Ebooks ({narratedEbooks.length})</h3>
          <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
            {narratedEbooks.map((b) => (
              <button key={b.id} type="button" className="clay-btn" onClick={() => navigate(34, { bookId: b.id })}>
                Narrate “{b.title}”
              </button>
            ))}
          </div>
        </ClayCard>
      </div>
    );
  }

  // Screen 31 — Audiobook Import
  if (currentScreen === 31) {
    const [bookTitle, setBookTitle] = useState("");
    const [author, setAuthor] = useState("");
    const [tracks, setTracks] = useState<AudiobookTrack[]>([]);

    const handleFiles = (e: React.ChangeEvent<HTMLInputElement>) => {
      const files = Array.from(e.target.files || []).sort((a, b) => a.name.localeCompare(b.name, undefined, { numeric: true }));
      let offset = 0;
      const mapped: AudiobookTrack[] = files.map((f, idx) => {
        const estDur = Math.max(60, Math.round(f.size / 16000));
        const tr: AudiobookTrack = {
          index: idx,
          title: f.name.replace(/\.[a-z0-9]+$/i, "").replace(/[_-]+/g, " "),
          fileName: f.name,
          durationSeconds: estDur,
          startOffsetSeconds: offset,
          confidence: 0.92,
          objectUrl: URL.createObjectURL(f),
          recognizedBy: "ordered_files",
        };
        offset += estDur;
        return tr;
      });
      setTracks(mapped);
      if (!bookTitle && files[0]) setBookTitle(files[0].name.replace(/\.[a-z0-9]+$/i, "").replace(/chapter\s*\d+/i, "").trim() || "Imported Audiobook");
    };

    const confirmImport = () => {
      if (tracks.length === 0) return showToast("Choose one or more audio files first.");
      const totalDur = tracks.reduce((s, t) => s + t.durationSeconds, 0);
      const newId = `book-aud-${Date.now()}`;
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
            title: bookTitle.trim() || "Imported Audiobook",
            author: author.trim() || "Unknown Author",
            readingStatus: "CURRENTLY_LISTENING",
            progressPercent: 0,
            currentPage: 0,
            audioDurationSeconds: totalDur,
            audioPositionSeconds: 0,
            attachments: [
              {
                id: `att-aud-${Date.now()}`,
                format: "MP3",
                fileName: `${tracks.length} grouped tracks`,
                fileSizeBytes: totalDur * 16000,
                sha256: `aud-${Date.now()}`,
                storagePolicy: "local_only",
                durationSeconds: totalDur,
                audioTracks: tracks,
                addedAt: new Date().toISOString(),
              },
            ],
            cycles: [{ id: `cycle-aud-${Date.now()}`, cycleNumber: 1, startedAt: new Date().toISOString().slice(0, 10), format: "Audiobook" }],
            createdAt: new Date().toISOString(),
            updatedAt: new Date().toISOString(),
          },
          ...p.books,
        ],
      }));
      showToast(`Grouped ${tracks.length} tracks into ONE audiobook!`);
      navigate(32, { bookId: newId });
    };

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader title="Audiobook Import" subtitle="MP3, M4A, M4B, AAC, WAV, FLAC, OGG & OPUS chapter grouping" screenNumber={31} />
        <ClayCard feature style={{ display: "grid", gap: 12 }}>
          <label className="clay-btn clay-btn-primary" style={{ cursor: "pointer", width: "fit-content" }}>
            Select Audio Files
            <input type="file" multiple accept=".mp3,.m4a,.m4b,.aac,.wav,.flac,.ogg,.opus" hidden onChange={handleFiles} />
          </label>
          <input className="clay-input" placeholder="Book Title" value={bookTitle} onChange={(e) => setBookTitle(e.target.value)} />
          <input className="clay-input" placeholder="Author" value={author} onChange={(e) => setAuthor(e.target.value)} />

          {tracks.length > 0 && (
            <div style={{ display: "grid", gap: 8 }}>
              <strong>Grouped Chapters ({tracks.length} files → 1 audiobook)</strong>
              {tracks.map((tr, idx) => (
                <div key={tr.index} className="clay-recessed" style={{ padding: 10, display: "flex", gap: 8, alignItems: "center" }}>
                  <span className="font-mono-meta" style={{ fontSize: 12 }}>#{idx + 1}</span>
                  <input
                    className="clay-input"
                    value={tr.title}
                    onChange={(e) => setTracks((prev) => prev.map((x, i) => (i === idx ? { ...x, title: e.target.value } : x)))}
                  />
                  <button
                    type="button"
                    className="clay-chip"
                    onClick={() => setTracks((prev) => prev.filter((_, i) => i !== idx))}
                  >
                    Remove
                  </button>
                </div>
              ))}
              <button type="button" className="clay-btn clay-btn-forest" onClick={confirmImport}>
                Confirm Import as Single Audiobook
              </button>
            </div>
          )}
        </ClayCard>
      </div>
    );
  }

  // Screen 32 — Audiobook Player
  if (currentScreen === 32) {
    const book = activeBooks.find((b) => b.id === (audioPlayback?.bookId || selectedBookId)) || activeBooks[0];
    if (!book) return <EmptySanctuaryState title="Import an audiobook to begin listening." actionLabel="Import Audiobook" onAction={() => navigate(31)} />;

    const audioAtt = book.attachments.find((a) => a.audioTracks && a.audioTracks.length > 0);
    const tracks = audioAtt?.audioTracks || [
      { index: 0, title: "Part I · Opening Chapters", fileName: "sample.mp3", durationSeconds: 300, startOffsetSeconds: 0, confidence: 0.95, recognizedBy: "embedded_metadata" as const },
    ];
    const [playing, setPlaying] = useState(Boolean(audioPlayback?.playing));
    const [pos, setPos] = useState(book.audioPositionSeconds || 0);
    const [speed, setSpeed] = useState(audioPlayback?.speed || 1.0);
    const [sleepMin, setSleepMin] = useState<number | null>(audioPlayback?.sleepTimerMinutes ?? null);
    const [immersive3D, setImmersive3D] = useState(true);
    const audioElRef = useRef<HTMLAudioElement | null>(null);
    const totalDur = Math.max(300, book.audioDurationSeconds || tracks.reduce((s, t) => s + t.durationSeconds, 0));

    useEffect(() => {
      if (!playing) return;
      const id = setInterval(() => {
        setPos((p) => Math.min(totalDur, p + speed));
      }, 1000);
      return () => clearInterval(id);
    }, [playing, speed, totalDur]);

    const togglePlay = () => {
      const next = !playing;
      setPlaying(next);
      setAudioPlayback({
        bookId: book.id,
        playing: next,
        trackIndex: 0,
        positionSec: Math.round(pos),
        speed,
        sleepTimerMinutes: sleepMin,
      });
      const firstTrackUrl = tracks[0]?.objectUrl;
      if (firstTrackUrl && audioElRef.current) {
        audioElRef.current.playbackRate = speed;
        if (next) void audioElRef.current.play().catch(() => {});
        else audioElRef.current.pause();
      } else if (typeof window !== "undefined" && "speechSynthesis" in window) {
        window.speechSynthesis.cancel();
        if (next) {
          const text = book.attachments.find((a) => a.chapters?.[0])?.chapters?.[0]?.text || book.synopsis;
          const utt = new SpeechSynthesisUtterance(text.slice(0, 420));
          utt.rate = Math.min(2.5, speed);
          window.speechSynthesis.speak(utt);
        }
      }
    };

    const addAudioBookmark = () => {
      mutateState((p) => ({
        ...p,
        bookmarks: [
          {
            id: `bm-aud-${Date.now()}`,
            bookId: book.id,
            cycleId: book.currentCycleId,
            chapterIndex: 0,
            chapterTitle: tracks[0]?.title || "Audio Chapter",
            audioTimestampSec: Math.round(pos),
            label: `Audio Bookmark @ ${fmtTime(pos)}`,
            createdAt: new Date().toISOString(),
          },
          ...p.bookmarks,
        ],
      }));
      showToast(`Saved audio bookmark at ${fmtTime(pos)}`);
    };

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title={book.title}
          subtitle={`${book.author} · ${fmtTime(pos)} / ${fmtTime(totalDur)}`}
          screenNumber={32}
          right={
            <>
              <button type="button" className="clay-btn" onClick={() => setImmersive3D(!immersive3D)}>
                {immersive3D ? "Standard Mode" : "Immersive 3D Book"}
              </button>
              <button type="button" className="clay-btn" onClick={() => navigate(36, { bookId: book.id })}>Read Along</button>
              <button type="button" className="clay-btn" onClick={() => navigate(26, { bookId: book.id })}>Read Instead</button>
            </>
          }
        />

        {tracks[0]?.objectUrl && <audio ref={audioElRef} src={tracks[0].objectUrl} preload="metadata" />}

        {immersive3D && (
          <ClayCard>
            <SanctuaryCanvas3D mode="book_inspect" books={state.books} selectedBook={book} sanctuary={state.sanctuary} dark={dark} height={260} />
          </ClayCard>
        )}

        <ClayCard feature style={{ display: "grid", gap: 14 }}>
          {/* Waveform visualizer bar */}
          <div style={{ display: "flex", alignItems: "flex-end", gap: 3, height: 46, padding: "0 4px" }} aria-hidden="true">
            {Array.from({ length: 44 }, (_, i) => {
              const h = 10 + Math.abs(Math.sin(i * 0.7 + (playing ? pos : 1))) * 34;
              const filled = i / 44 <= pos / totalDur;
              return (
                <div
                  key={i}
                  style={{
                    flex: 1,
                    height: h,
                    borderRadius: 99,
                    background: filled ? "var(--oxblood)" : "var(--border-clay)",
                    transition: "height 160ms ease",
                  }}
                />
              );
            })}
          </div>

          <input
            type="range"
            min={0}
            max={totalDur}
            value={pos}
            onChange={(e) => setPos(Number(e.target.value))}
            style={{ width: "100%" }}
            aria-label="Audiobook seek slider"
          />

          <div style={{ display: "flex", justifyContent: "center", gap: 10, flexWrap: "wrap", alignItems: "center" }}>
            <button type="button" className="clay-btn" onClick={() => setPos((p) => Math.max(0, p - 15))}>-15s Rewind</button>
            <button type="button" className="clay-btn clay-btn-primary" style={{ minWidth: 120 }} onClick={togglePlay}>
              {playing ? "Pause" : "Play"}
            </button>
            <button type="button" className="clay-btn" onClick={() => setPos((p) => Math.min(totalDur, p + 30))}>+30s Forward</button>
            <select className="clay-input" style={{ width: "auto" }} value={speed} onChange={(e) => setSpeed(Number(e.target.value))}>
              {[0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0].map((sp) => (
                <option key={sp} value={sp}>{sp}× Speed</option>
              ))}
            </select>
            <select
              className="clay-input"
              style={{ width: "auto" }}
              value={sleepMin ?? ""}
              onChange={(e) => setSleepMin(e.target.value ? Number(e.target.value) : null)}
            >
              <option value="">Sleep Timer: Off</option>
              {[5, 15, 30, 45, 60].map((m) => <option key={m} value={m}>{m} min</option>)}
            </select>
          </div>

          <div style={{ display: "flex", gap: 8, justifyContent: "center", flexWrap: "wrap" }}>
            <button type="button" className="clay-btn" onClick={addAudioBookmark}>Bookmark Timestamp</button>
            <button type="button" className="clay-btn" onClick={() => navigate(66, { bookId: book.id })}>Dictate Reaction</button>
            <button type="button" className="clay-btn" onClick={() => navigate(37)}>Listening Environment</button>
            <button type="button" className="clay-btn" onClick={() => navigate(38)}>Audio Journal</button>
            <button type="button" className="clay-btn" onClick={() => navigate(39)}>Driving Mode & Recap</button>
          </div>
        </ClayCard>
      </div>
    );
  }

  // Screen 33 — Intelligent Chapter Recognition
  if (currentScreen === 33) {
    const book = activeBooks.find((b) => b.id === selectedBookId) || activeBooks[0];
    const [tracks, setTracks] = useState<AudiobookTrack[]>(
      () =>
        book?.attachments.find((a) => a.audioTracks)?.audioTracks || [
          { index: 0, title: "Part I · Conscription Day", fileName: "01.mp3", durationSeconds: 240, startOffsetSeconds: 0, confidence: 0.98, recognizedBy: "embedded_metadata" },
          { index: 1, title: "Part II · The Parapet", fileName: "02.mp3", durationSeconds: 310, startOffsetSeconds: 240, confidence: 0.94, recognizedBy: "ordered_files" },
        ]
    );

    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader title="Intelligent Chapter Recognition" subtitle="Non-destructive boundary editing & recognition confidence" screenNumber={33} />
        <ClayCard style={{ display: "grid", gap: 10 }}>
          {tracks.map((t, i) => (
            <div key={t.index} className="clay-recessed" style={{ padding: 12, display: "flex", gap: 10, alignItems: "center", flexWrap: "wrap" }}>
              <span className="font-mono-meta" style={{ fontSize: 12 }}>Ch {i + 1}</span>
              <input className="clay-input" style={{ flex: 1 }} value={t.title} onChange={(e) => setTracks((prev) => prev.map((x, idx) => (idx === i ? { ...x, title: e.target.value } : x)))} />
              <span className="font-mono-meta" style={{ fontSize: 12, color: "var(--forest)" }}>
                {Math.round(t.confidence * 100)}% ({t.recognizedBy})
              </span>
              <button
                type="button"
                className="clay-chip"
                onClick={() => {
                  const half = Math.max(30, Math.round(t.durationSeconds / 2));
                  setTracks((prev) => [
                    ...prev.slice(0, i),
                    { ...t, durationSeconds: half },
                    { ...t, index: prev.length, title: `${t.title} (Part B)`, startOffsetSeconds: t.startOffsetSeconds + half, durationSeconds: t.durationSeconds - half, recognizedBy: "manual" },
                    ...prev.slice(i + 1),
                  ]);
                }}
              >
                Split Chapter
              </button>
            </div>
          ))}
          <button type="button" className="clay-btn clay-btn-primary" onClick={() => showToast("Confirmed chapter map non-destructively.")}>
            Confirm Chapters
          </button>
        </ClayCard>
      </div>
    );
  }

  // Screen 34 — AI Narration & Full-Cast Synthesis
  if (currentScreen === 34) {
    const book = activeBooks.find((b) => b.id === selectedBookId) || activeBooks[0];
    const text = book?.attachments.find((a) => a.chapters?.[0])?.chapters?.[0]?.text || book?.synopsis || "";
    const segments = useMemo(() => segmentDialogueForCast(text), [text]);
    const [speakingIdx, setSpeakingIdx] = useState<number | null>(null);

    const speakCast = () => {
      if (typeof window === "undefined" || !("speechSynthesis" in window)) {
        return showToast("Device Web Speech synthesis is unavailable in this environment.");
      }
      window.speechSynthesis.cancel();
      segments.forEach((seg, idx) => {
        const u = new SpeechSynthesisUtterance(seg.text);
        u.pitch = state.readerPrefs.aiNarrationMode === "narrator_dialogue" ? seg.voicePitch : 1.0;
        u.rate = state.readerPrefs.narrationSpeed;
        u.onstart = () => setSpeakingIdx(idx);
        u.onend = () => idx === segments.length - 1 && setSpeakingIdx(null);
        window.speechSynthesis.speak(u);
      });
    };

    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader title="AI & Full-Cast Narration" subtitle="Synthesize EPUB/PDF text with narrator & character dialogue voices" screenNumber={34} />
        <ClayCard feature style={{ display: "grid", gap: 12 }}>
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
            {(["standard", "expressive", "character", "narrator_dialogue", "custom"] as const).map((m) => (
              <button
                key={m}
                type="button"
                className={`clay-chip ${state.readerPrefs.aiNarrationMode === m ? "active" : ""}`}
                onClick={() => mutateState((p) => ({ ...p, readerPrefs: { ...p.readerPrefs, aiNarrationMode: m } }))}
              >
                {m.replace("_", " & ")}
              </button>
            ))}
          </div>
          <div style={{ display: "flex", gap: 10 }}>
            <button type="button" className="clay-btn clay-btn-primary" onClick={speakCast}>Play Full-Cast Narration</button>
            <button type="button" className="clay-btn" onClick={() => { window.speechSynthesis?.cancel(); setSpeakingIdx(null); }}>Stop</button>
          </div>
          <div style={{ display: "grid", gap: 8 }}>
            {segments.map((seg, i) => (
              <div
                key={i}
                className="clay-recessed"
                style={{
                  padding: 10,
                  borderLeft: `4px solid ${seg.speaker === "Narrator" ? "var(--brass)" : "var(--oxblood)"}`,
                  background: speakingIdx === i ? "rgba(194,155,71,0.22)" : undefined,
                }}
              >
                <strong style={{ fontSize: 12 }}>{seg.speaker}:</strong> <span>{seg.text}</span>
              </div>
            ))}
          </div>
        </ClayCard>
      </div>
    );
  }

  // Screen 35 — Audiobook–Ebook Alignment
  if (currentScreen === 35) {
    const book = activeBooks.find((b) => b.id === selectedBookId) || activeBooks[0];
    const chapters = book?.attachments.find((a) => a.chapters)?.chapters || [];
    const tracks = book?.attachments.find((a) => a.audioTracks)?.audioTracks || [];
    const alignment = useMemo(() => alignAudiobookToEbook(chapters, tracks), [chapters, tracks]);

    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader title="Audiobook–Ebook Alignment" subtitle="Genuine structure & timestamp anchors (never blind percentages)" screenNumber={35} />
        <ClayCard style={{ display: "grid", gap: 12 }}>
          <div>{alignment.summary}</div>
          {alignment.matches.map((m) => (
            <div key={m.chapterIndex} className="clay-recessed" style={{ padding: 12, display: "flex", justifyContent: "space-between", flexWrap: "wrap" }}>
              <div>
                <strong>{m.chapterTitle}</strong>
                <div style={{ fontSize: 12, color: "var(--text-meta)" }}>{m.method}</div>
              </div>
              <div className="font-mono-meta" style={{ fontSize: 12 }}>
                {fmtTime(m.audioStartSec)} – {fmtTime(m.audioEndSec)} · {Math.round(m.confidence * 100)}%
              </div>
            </div>
          ))}
          <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(36, { bookId: book?.id })}>
            Launch Immersive Read-Along
          </button>
        </ClayCard>
      </div>
    );
  }

  // Screen 36 — Immersive Read-Along
  if (currentScreen === 36) {
    const book = activeBooks.find((b) => b.id === selectedBookId) || activeBooks[0];
    const ch = book?.attachments.find((a) => a.chapters?.[0])?.chapters?.[0];
    const sentences = (ch?.text || book?.synopsis || "").split(/(?<=[.!?])\s+/).filter(Boolean);
    const [activeSentence, setActiveSentence] = useState(0);
    const [playing, setPlaying] = useState(false);

    useEffect(() => {
      if (!playing) return;
      const id = setInterval(() => {
        setActiveSentence((s) => (s + 1 < sentences.length ? s + 1 : 0));
      }, 2200);
      return () => clearInterval(id);
    }, [playing, sentences.length]);

    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader
          title={`Read-Along: ${book?.title || ""}`}
          subtitle="Synchronized sentence highlighting & tap-to-seek"
          screenNumber={36}
          right={
            <button type="button" className="clay-btn clay-btn-primary" onClick={() => setPlaying(!playing)}>
              {playing ? "Pause Narration" : "Follow Narration"}
            </button>
          }
        />
        <ClayCard feature style={{ fontFamily: "var(--font-serif)", fontSize: 19, lineHeight: 1.8 }}>
          {sentences.map((sent, idx) => (
            <span
              key={idx}
              onClick={() => setActiveSentence(idx)}
              style={{
                cursor: "pointer",
                padding: "2px 4px",
                borderRadius: 6,
                background: activeSentence === idx ? "rgba(194,155,71,0.34)" : "transparent",
                transition: "background 200ms ease",
              }}
            >
              {sent}{" "}
            </span>
          ))}
        </ClayCard>
      </div>
    );
  }

  // Screen 37 — Listening Environment
  if (currentScreen === 37) {
    const [cinematicMode, setCinematicMode] = useState(false);
    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader title="Listening Environment" subtitle="3D Sanctuary & Cinematic Audiobook Mode" screenNumber={37} />
        <SanctuaryCanvas3D mode="sanctuary_home" shelf={state.shelves[0]} books={activeBooks} sanctuary={state.sanctuary} dark={dark} height={320} />
        <ClayCard style={{ display: "flex", gap: 10, flexWrap: "wrap", alignItems: "center" }}>
          {(["Vintage Library", "Midnight Study", "Botanical Retreat", "Fantasy Sanctuary", "Minimal Reading Room"] as const).map((env) => (
            <button
              key={env}
              type="button"
              className={`clay-chip ${state.sanctuary.environment === env ? "active" : ""}`}
              onClick={() => mutateState((p) => ({ ...p, sanctuary: { ...p.sanctuary, environment: env } }))}
            >
              {env}
            </button>
          ))}
          <button type="button" className={`clay-btn ${cinematicMode ? "clay-btn-brass" : ""}`} onClick={() => setCinematicMode(!cinematicMode)}>
            Cinematic Story-Aware Mood: {cinematicMode ? "ON (Spoiler-safe)" : "OFF"}
          </button>
        </ClayCard>
      </div>
    );
  }

  // Screen 38 — Audio Journal
  if (currentScreen === 38) {
    const audioBookmarks = state.bookmarks.filter((b) => b.audioTimestampSec !== undefined);
    const audioTranscripts = state.transcriptions.filter((t) => t.audiobookTimestampSec !== undefined || t.bookId);
    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader
          title="Audio Journal"
          subtitle="Timestamped bookmarks & dictated reactions linked to Unified Journal"
          screenNumber={38}
          right={
            <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(66)}>
              Pause & Dictate Reaction
            </button>
          }
        />
        <ClayCard>
          <h3 className="font-serif" style={{ margin: "0 0 10px" }}>Timestamped Bookmarks ({audioBookmarks.length})</h3>
          {audioBookmarks.map((bm) => (
            <div key={bm.id} className="clay-recessed" style={{ padding: 10, marginBottom: 8 }}>
              <strong>{bm.label}</strong> · <span className="font-mono-meta">{fmtTime(bm.audioTimestampSec || 0)}</span>
              {bm.note && <div style={{ fontSize: 13 }}>{bm.note}</div>}
            </div>
          ))}
        </ClayCard>
        <ClayCard>
          <h3 className="font-serif" style={{ margin: "0 0 10px" }}>Voice Reactions & Notes ({audioTranscripts.length})</h3>
          {audioTranscripts.map((tr) => (
            <div key={tr.documentId} className="clay-recessed" style={{ padding: 10, marginBottom: 8 }}>
              <strong>{tr.title}</strong>
              <p style={{ margin: "4px 0 0", fontSize: 13 }}>{tr.currentEditedText}</p>
            </div>
          ))}
        </ClayCard>
      </div>
    );
  }

  // Screen 39 — Listening Sessions, Recap & Driving Mode
  const [drivingMode, setDrivingMode] = useState(false);
  const listenSessions = state.sessions.filter((s) => s.kind !== "reading");
  return (
    <div style={{ display: "grid", gap: 16 }}>
      <SectionHeader
        title="Listening Sessions & Management"
        subtitle="Actual listening time vs playback speed content, recap & Driving Mode"
        screenNumber={39}
        right={
          <button type="button" className={`clay-btn ${drivingMode ? "clay-btn-primary" : ""}`} onClick={() => setDrivingMode(!drivingMode)}>
            {drivingMode ? "Exit Driving Mode" : "Driving-Friendly Mode"}
          </button>
        }
      />

      {drivingMode && (
        <ClayCard feature style={{ textAlign: "center", display: "grid", gap: 16, padding: 32 }}>
          <h2 className="font-serif" style={{ margin: 0, fontSize: 28 }}>Driving Mode · Large Controls</h2>
          <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 14 }}>
            <button type="button" className="clay-btn" style={{ minHeight: 74, fontSize: 20 }} onClick={() => showToast("Rewound 15s")}>-15s</button>
            <button type="button" className="clay-btn" style={{ minHeight: 74, fontSize: 20 }} onClick={() => showToast("Forwarded 30s")}>+30s</button>
          </div>
          <button type="button" className="clay-btn clay-btn-primary" style={{ minHeight: 82, fontSize: 22 }} onClick={() => setAudioPlayback((a) => (a ? { ...a, playing: !a.playing } : a))}>
            {audioPlayback?.playing ? "PAUSE" : "PLAY AUDIOBOOK"}
          </button>
        </ClayCard>
      )}

      <ClayCard>
        <h3 className="font-serif" style={{ margin: "0 0 8px" }}>Previously in This Book (Spoiler-Safe Recap)</h3>
        <p style={{ margin: 0, fontSize: 14 }}>
          Up to your current chapter: You’ve followed the opening journeys, journal reflections, and saved bookmarks without revealing unread chapters ahead.
        </p>
      </ClayCard>

      <ClayCard>
        <h3 className="font-serif" style={{ margin: "0 0 10px" }}>Logged Listening Sessions ({listenSessions.length})</h3>
        {listenSessions.map((s) => (
          <div key={s.id} className="clay-recessed" style={{ padding: 10, marginBottom: 8, display: "flex", justifyContent: "space-between", flexWrap: "wrap" }}>
            <span>{activeBooks.find((b) => b.id === s.bookId)?.title} · {s.playbackSpeed}× speed</span>
            <span className="font-mono-meta" style={{ fontSize: 12 }}>
              Actual: {Math.round(s.actualDurationSeconds / 60)}m · Content: {Math.round(s.contentDurationSeconds / 60)}m
            </span>
          </div>
        ))}
      </ClayCard>
    </div>
  );
};
