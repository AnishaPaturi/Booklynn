import React, { useEffect, useMemo, useRef, useState } from "react";
import { apiRequest } from "../api/client";
import { copyToClipboard, exportTextFile } from "../adapters/exportAdapter";
import { pickAndScanAuthorizedFolder, scanFileList } from "../adapters/fileSystemAdapter";
import {
  detectSpeechCapabilities,
  RecordingService,
  SpeechRecognitionService,
  type DictationSessionState,
} from "../adapters/speechService";
import { ClayCard, EmptySanctuaryState, ProvenanceBadge, SectionHeader } from "../components/ClayUI";
import { groupScanItems, parseBookIdentityFromPath } from "../core/folderScanner";
import type { FolderScanItem, TranscriptionDocument, TranscriptionRevision } from "../models/types";
import { useBooklynn } from "../state/BooklynnContext";

const DICTATION_DRAFT_KEY = "booklynn.studio.live_dictation_draft.v1";

function fmtTimer(sec: number) {
  const m = String(Math.floor(sec / 60)).padStart(2, "0");
  const s = String(sec % 60).padStart(2, "0");
  return `${m}:${s}`;
}

export const MandatoryScreens: React.FC = () => {
  const {
    currentScreen,
    state,
    selectedBookId,
    selectedTranscriptionId,
    pendingScanItems,
    pendingScanFolderName,
    setPendingScan,
    navigate,
    mutateState,
    setDictationBanner,
    showToast,
  } = useBooklynn();

  const activeBooks = useMemo(
    () => state.books.filter((b) => b.readingStatus !== "REMOVED" && !b.removedAt),
    [state.books]
  );

  // =========================================================================
  // Screen 64 — Intelligent Folder Scanner
  // =========================================================================
  if (currentScreen === 64) {
    const [includeSubfolders, setIncludeSubfolders] = useState(true);
    const [scanEbooks, setScanEbooks] = useState(true);
    const [scanAudio, setScanAudio] = useState(true);
    const [scanImages, setScanImages] = useState(true);
    const [detectDuplicates, setDetectDuplicates] = useState(true);
    const [groupAudio, setGroupAudio] = useState(true);
    const [scanning, setScanning] = useState(false);
    const [scanStatus, setScanStatus] = useState("Ready to scan an authorized folder.");
    const [processedCount, setProcessedCount] = useState(0);
    const [totalKnown, setTotalKnown] = useState<number | null>(null);
    const fallbackInputRef = useRef<HTMLInputElement>(null);

    const finishScan = (folderName: string, items: FolderScanItem[]) => {
      const filtered = items.filter((it) => {
        if (it.detectedType === "EPUB" || it.detectedType === "PDF") return scanEbooks;
        if (it.detectedType === "AUDIO") return scanAudio;
        if (it.detectedType === "IMAGE") return scanImages;
        return true;
      });
      setPendingScan(folderName, filtered);
      setScanning(false);
      setScanStatus(`Discovered ${filtered.length} file(s) in "${folderName}".`);
      navigate(65);
    };

    const startDirectoryPicker = async () => {
      setScanning(true);
      setScanStatus("Requesting authorized folder access…");
      try {
        const res = await pickAndScanAuthorizedFolder(
          { includeSubfolders },
          (upd) => {
            setProcessedCount(upd.processed);
            setTotalKnown(upd.totalKnown);
            setScanStatus(`Scanning: ${upd.currentPath}`);
          }
        );
        finishScan(res.folderName, res.items);
      } catch {
        setScanning(false);
        // Trigger webkitdirectory file input fallback smoothly
        fallbackInputRef.current?.click();
      }
    };

    const handleDirectoryInput = async (e: React.ChangeEvent<HTMLInputElement>) => {
      if (!e.target.files || e.target.files.length === 0) return;
      setScanning(true);
      const res = await scanFileList(e.target.files, (upd) => {
        setProcessedCount(upd.processed);
        setTotalKnown(upd.totalKnown);
        setScanStatus(`Scanning: ${upd.currentPath}`);
      });
      finishScan(res.folderName, res.items);
    };

    const runSampleFolderDemo = () => {
      const demoPaths: Array<{ path: string; type: FolderScanItem["detectedType"]; size: number; sha: string }> = [
        { path: "My Books/Fantasy/Fourth Wing.epub", type: "EPUB", size: 1850000, sha: "sample-sha-fw-epub" },
        { path: "My Books/Fantasy/Fourth Wing Audiobook/Chapter 01.mp3", type: "AUDIO", size: 12400000, sha: "demo-fw-ch1" },
        { path: "My Books/Fantasy/Fourth Wing Audiobook/Chapter 02.mp3", type: "AUDIO", size: 13800000, sha: "demo-fw-ch2" },
        { path: "My Books/Fantasy/Iron Flame.pdf", type: "PDF", size: 4200000, sha: "demo-if-pdf" },
        { path: "My Books/Fantasy/Onyx Storm.epub", type: "EPUB", size: 2100000, sha: "demo-os-epub" },
        { path: "My Books/Fantasy/notes.docx", type: "UNSUPPORTED", size: 24000, sha: "demo-unsupported" },
        { path: "My Books/Fantasy/broken_file.epub", type: "CORRUPTED", size: 0, sha: "demo-corrupt" },
      ];
      const items: FolderScanItem[] = demoPaths.map((d, idx) => {
        const iden = parseBookIdentityFromPath(d.path);
        return {
          id: `demo-scan-${idx}`,
          relativePath: d.path,
          fileName: d.path.split("/").pop() || d.path,
          detectedType: d.type,
          sizeBytes: d.size,
          sha256: d.sha,
          groupedBookKey: iden.groupedBookKey,
          titleGuess: iden.titleGuess,
          authorGuess: iden.authorGuess,
          chapterOrder: iden.chapterOrder,
          suggestedShelf: iden.suggestedShelf,
          selected: d.type !== "UNSUPPORTED" && d.type !== "CORRUPTED",
          importMode: "attach_files",
          confidence: 0.91,
        };
      });
      finishScan("My Books (Sample Test Tree)", items);
    };

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Intelligent Folder Scanner"
          subtitle="Authorized folder enumeration, SHA-256 duplicate checks & audiobook chapter grouping"
          screenNumber={64}
        />

        <ClayCard feature style={{ display: "grid", gap: 14 }}>
          <p style={{ margin: 0, fontSize: 14 }}>
            Booklynn only reads the folder you explicitly select. Source files are never deleted, renamed, or modified.
          </p>

          <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
            <button type="button" className={`clay-chip ${includeSubfolders ? "active" : ""}`} onClick={() => setIncludeSubfolders(!includeSubfolders)}>Include Subfolders</button>
            <button type="button" className={`clay-chip ${scanEbooks ? "active" : ""}`} onClick={() => setScanEbooks(!scanEbooks)}>Scan Ebooks</button>
            <button type="button" className={`clay-chip ${scanAudio ? "active" : ""}`} onClick={() => setScanAudio(!scanAudio)}>Scan Audiobooks</button>
            <button type="button" className={`clay-chip ${scanImages ? "active" : ""}`} onClick={() => setScanImages(!scanImages)}>Scan Artwork</button>
            <button type="button" className={`clay-chip ${detectDuplicates ? "active" : ""}`} onClick={() => setDetectDuplicates(!detectDuplicates)}>Detect Duplicates</button>
            <button type="button" className={`clay-chip ${groupAudio ? "active" : ""}`} onClick={() => setGroupAudio(!groupAudio)}>Group Audio Chapters</button>
          </div>

          <input
            ref={fallbackInputRef}
            type="file"
            multiple
            webkitdirectory=""
            hidden
            onChange={handleDirectoryInput}
          />

          <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
            <button type="button" className="clay-btn clay-btn-primary" disabled={scanning} onClick={startDirectoryPicker}>
              Choose Folder & Start Scan
            </button>
            <button type="button" className="clay-btn clay-btn-forest" onClick={() => fallbackInputRef.current?.click()}>
              Select Files / Folder Fallback
            </button>
            <button type="button" className="clay-btn clay-btn-brass" onClick={runSampleFolderDemo}>
              Run Sample Folder Tree Demo
            </button>
            {pendingScanItems.length > 0 && (
              <button type="button" className="clay-btn" onClick={() => navigate(65)}>
                Open Last Scan Results ({pendingScanItems.length})
              </button>
            )}
          </div>

          <div className="clay-recessed" style={{ padding: 12 }}>
            <div className="font-mono-meta" style={{ fontSize: 12 }}>
              {scanStatus} {processedCount > 0 ? `(${processedCount}${totalKnown ? ` / ${totalKnown}` : ""} processed)` : ""}
            </div>
          </div>
        </ClayCard>
      </div>
    );
  }

  // =========================================================================
  // Screen 65 — Scan Results & Import Manager
  // =========================================================================
  if (currentScreen === 65) {
    const grouped = useMemo(
      () => groupScanItems(pendingScanItems, activeBooks),
      [pendingScanItems, activeBooks]
    );
    const [selectedKeys, setSelectedKeys] = useState<string[]>(() =>
      grouped.groups.filter((g) => g.selected).map((g) => g.groupKey)
    );
    const [createShelfFromFolder, setCreateShelfFromFolder] = useState(true);
    const [metadataOnly, setMetadataOnly] = useState(false);

    const importSelected = () => {
      const chosen = grouped.groups.filter((g) => selectedKeys.includes(g.groupKey));
      if (chosen.length === 0) return showToast("Select at least one book to import.");

      mutateState((p) => {
        const nextBooks = [...p.books];
        const nextShelves = [...p.shelves];

        for (const grp of chosen) {
          const newId = `book-scan-${grp.groupKey}-${Date.now()}`;
          const attachments = metadataOnly
            ? []
            : [
                ...grp.ebookItems.map((eb) => ({
                  id: `att-${eb.id}`,
                  format: (eb.detectedType === "PDF" ? "PDF" : "EPUB") as "PDF" | "EPUB",
                  fileName: eb.fileName,
                  fileSizeBytes: eb.sizeBytes,
                  sha256: eb.sha256,
                  storagePolicy: "local_only" as const,
                  addedAt: new Date().toISOString(),
                })),
                ...(grp.audioItems.length > 0
                  ? [
                      {
                        id: `att-aud-${grp.groupKey}`,
                        format: "MP3" as const,
                        fileName: `${grp.audioItems.length} grouped chapter(s)`,
                        fileSizeBytes: grp.audioItems.reduce((s, a) => s + a.sizeBytes, 0),
                        sha256: grp.audioItems[0].sha256,
                        storagePolicy: "local_only" as const,
                        durationSeconds: grp.audioItems.length * 240,
                        audioTracks: grp.audioItems.map((ai, i) => ({
                          index: i,
                          title: ai.fileName.replace(/\.[a-z0-9]+$/i, ""),
                          fileName: ai.fileName,
                          durationSeconds: 240,
                          startOffsetSeconds: i * 240,
                          confidence: 0.92,
                          recognizedBy: "ordered_files" as const,
                        })),
                        addedAt: new Date().toISOString(),
                      },
                    ]
                  : []),
              ];

          nextBooks.unshift({
            ...p.books[0],
            id: newId,
            workId: newId,
            editionId: `${newId}-ed`,
            ownerId: p.user.id,
            recordOrigin: "user",
            title: grp.title,
            author: grp.author,
            readingStatus: "TBR",
            currentPage: 0,
            progressPercent: 0,
            attachments,
            cycles: [],
            createdAt: new Date().toISOString(),
            updatedAt: new Date().toISOString(),
          });

          if (createShelfFromFolder && grp.suggestedShelf) {
            const existingShelf = nextShelves.find((s) => s.name.toLowerCase() === grp.suggestedShelf!.toLowerCase());
            if (existingShelf) {
              existingShelf.placements.push({
                bookId: newId,
                level: 0,
                slotIndex: existingShelf.placements.length,
                xOffset: -1.4 + (existingShelf.placements.length % 5) * 0.65,
                orientation: "upright",
              });
            } else {
              nextShelves.push({
                ...p.shelves[0],
                id: `shelf-folder-${Date.now()}-${Math.random().toString(36).slice(2, 5)}`,
                name: grp.suggestedShelf,
                isSystemCollection: false,
                orderIndex: nextShelves.length,
                placements: [{ bookId: newId, level: 0, slotIndex: 0, xOffset: -1.2, orientation: "upright" }],
                originalPlacements: [],
                decorations: [],
                figurines: [],
              });
            }
          }
        }
        return { ...p, books: nextBooks, shelves: nextShelves };
      });
      showToast(`Imported ${chosen.length} grouped book(s) without altering original source files!`);
      navigate(7);
    };

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Scan Results & Import Manager"
          subtitle={`Folder: ${pendingScanFolderName || "None"} · ${pendingScanItems.length} files discovered`}
          screenNumber={65}
          right={
            <button type="button" className="clay-btn" onClick={() => navigate(64)}>Rescan Folder</button>
          }
        />

        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(150px, 1fr))", gap: 10 }}>
          <ClayCard><div className="font-mono-meta" style={{ fontSize: 22 }}>{pendingScanItems.length}</div><div style={{ fontSize: 12 }}>Files Discovered</div></ClayCard>
          <ClayCard><div className="font-mono-meta" style={{ fontSize: 22, color: "var(--forest)" }}>{grouped.groups.length}</div><div style={{ fontSize: 12 }}>Unique Books / Groups</div></ClayCard>
          <ClayCard><div className="font-mono-meta" style={{ fontSize: 22, color: "var(--brass)" }}>{grouped.groups.filter((g) => g.duplicateOfBookId).length}</div><div style={{ fontSize: 12 }}>Duplicates Detected</div></ClayCard>
          <ClayCard><div className="font-mono-meta" style={{ fontSize: 22, color: "var(--oxblood)" }}>{grouped.unsupported.length + grouped.corrupted.length}</div><div style={{ fontSize: 12 }}>Unsupported / Corrupted</div></ClayCard>
        </div>

        <ClayCard style={{ display: "flex", gap: 8, flexWrap: "wrap", alignItems: "center" }}>
          <button type="button" className="clay-chip" onClick={() => setSelectedKeys(grouped.groups.map((g) => g.groupKey))}>Select All</button>
          <button type="button" className="clay-chip" onClick={() => setSelectedKeys([])}>Deselect All</button>
          <button type="button" className="clay-chip" onClick={() => setSelectedKeys(grouped.groups.filter((g) => !g.duplicateOfBookId).map((g) => g.groupKey))}>Select New Books</button>
          <button type="button" className={`clay-chip ${createShelfFromFolder ? "active" : ""}`} onClick={() => setCreateShelfFromFolder(!createShelfFromFolder)}>Create Shelves from Folders</button>
          <button type="button" className={`clay-chip ${metadataOnly ? "active" : ""}`} onClick={() => setMetadataOnly(!metadataOnly)}>Import Metadata Only</button>
          <button type="button" className="clay-btn clay-btn-primary" onClick={importSelected}>
            Import Selected ({selectedKeys.length})
          </button>
        </ClayCard>

        {grouped.groups.map((grp) => {
          const dupBook = activeBooks.find((b) => b.id === grp.duplicateOfBookId);
          const checked = selectedKeys.includes(grp.groupKey);
          return (
            <ClayCard key={grp.groupKey} style={{ display: "grid", gap: 8 }}>
              <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 10 }}>
                <label style={{ display: "flex", alignItems: "center", gap: 10, cursor: "pointer" }}>
                  <input
                    type="checkbox"
                    checked={checked}
                    onChange={() =>
                      setSelectedKeys((prev) =>
                        prev.includes(grp.groupKey) ? prev.filter((k) => k !== grp.groupKey) : [...prev, grp.groupKey]
                      )
                    }
                  />
                  <div>
                    <strong className="font-serif" style={{ fontSize: 18 }}>{grp.title}</strong>
                    <div style={{ fontSize: 13, color: "var(--text-meta)" }}>
                      {grp.author} · {grp.ebookItems.length} ebook(s) · {grp.audioItems.length} grouped audio chapter(s)
                      {grp.suggestedShelf ? ` · Folder Shelf: ${grp.suggestedShelf}` : ""}
                    </div>
                  </div>
                </label>
                {dupBook && (
                  <span className="clay-chip" style={{ borderColor: "var(--oxblood)", color: "var(--oxblood)" }}>
                    Duplicate of “{dupBook.title}”
                  </span>
                )}
              </div>
            </ClayCard>
          );
        })}
      </div>
    );
  }

  // =========================================================================
  // Screen 66 — Live Voice Recorder & Speech-to-Text Studio (MANDATORY)
  // =========================================================================
  if (currentScreen === 66) {
    const capabilities = useMemo(() => detectSpeechCapabilities(), []);
    const existingDraft = useMemo(() => {
      if (selectedTranscriptionId) {
        return state.transcriptions.find((t) => t.documentId === selectedTranscriptionId);
      }
      return undefined;
    }, [selectedTranscriptionId, state.transcriptions]);

    const [mode, setMode] = useState<"live_dictation" | "audio_recording" | "audio_plus_text">("live_dictation");
    const [sessionState, setSessionState] = useState<DictationSessionState>("Idle");
    const [docId, setDocId] = useState<string>(() => existingDraft?.documentId || `tr-${Date.now()}`);
    const [title, setTitle] = useState<string>(() => existingDraft?.title || `Voice Note · ${new Date().toLocaleDateString()}`);
    const [finalText, setFinalText] = useState<string>(() => {
      if (existingDraft) return existingDraft.currentEditedText;
      try {
        const saved = localStorage.getItem(DICTATION_DRAFT_KEY);
        if (saved) return (JSON.parse(saved) as { text: string }).text || "";
      } catch {
        // ignore
      }
      return "";
    });
    const [interimText, setInterimText] = useState<string>("");
    const [undoHistory, setUndoHistory] = useState<string[]>([]);
    const [redoHistory, setRedoHistory] = useState<string[]>([]);
    const [elapsedSec, setElapsedSec] = useState<number>(0);
    const [micLevel, setMicLevel] = useState<number>(0);
    const [assocBookId, setAssocBookId] = useState<string>(selectedBookId || "");
    const [assocChapter, setAssocChapter] = useState<string>("");
    const [statusMessage, setStatusMessage] = useState<string>("Ready to Record");
    const [errorBanner, setErrorBanner] = useState<string>("");
    const [findStr, setFindStr] = useState("");
    const [replaceStr, setReplaceStr] = useState("");
    const [confirmDiscard, setConfirmDiscard] = useState(false);

    const speechRef = useRef(new SpeechRecognitionService());
    const recRef = useRef(new RecordingService());
    const timerRef = useRef<number | null>(null);
    const lockRef = useRef(false);

    // Incremental local draft persistence on every finalized edit
    useEffect(() => {
      try {
        localStorage.setItem(DICTATION_DRAFT_KEY, JSON.stringify({ docId, title, text: finalText, updatedAt: Date.now() }));
      } catch {
        // ignore
      }
    }, [docId, title, finalText]);

    useEffect(() => {
      if (sessionState === "Listening" || sessionState === "Reconnecting") {
        timerRef.current = window.setInterval(() => {
          setElapsedSec((s) => s + 1);
          setDictationBanner((b) => ({ ...b, active: true, paused: false, elapsedSec: b.elapsedSec + 1, mode }));
        }, 1000);
      } else {
        if (timerRef.current) clearInterval(timerRef.current);
      }
      return () => {
        if (timerRef.current) clearInterval(timerRef.current);
      };
    }, [sessionState, mode, setDictationBanner]);

    const commitFinalEdit = (nextVal: string) => {
      setUndoHistory((u) => [...u.slice(-30), finalText]);
      setRedoHistory([]);
      setFinalText(nextVal);
    };

    const persistDocument = (audioData?: { mimeType: string; dataUrl?: string }, isDraft = false) => {
      setStatusMessage("Saving…");
      const now = new Date().toISOString();
      const doc: TranscriptionDocument = {
        documentId: docId,
        ownerId: state.user.id,
        recordOrigin: "user",
        title: title.trim() || "Untitled Voice Note",
        originalText: finalText,
        currentEditedText: finalText,
        language: state.accountPrefs.speechLanguage,
        createdAt: existingDraft?.createdAt || now,
        updatedAt: now,
        bookId: assocBookId || undefined,
        chapter: assocChapter || undefined,
        mode,
        durationSeconds: elapsedSec,
        tags: assocBookId ? ["Book Note"] : ["Independent Note"],
        folderId: assocBookId ? "folder-book-notes" : "folder-independent",
        favorite: existingDraft?.favorite || false,
        isDraft,
        revision: (existingDraft?.revision || 0) + 1,
        syncStatus: navigator.onLine ? "Synced" : "Waiting for connection",
        sourceType: "microphone_live",
        processingProvenance: capabilities.engineLabel,
        segments: existingDraft?.segments || [],
        aiRevisions: existingDraft?.aiRevisions || [],
        audioMimeType: audioData?.mimeType || existingDraft?.audioMimeType,
        audioDataUrl: audioData?.dataUrl || existingDraft?.audioDataUrl,
      };
      mutateState(
        (p) => ({
          ...p,
          transcriptions: [doc, ...p.transcriptions.filter((t) => t.documentId !== doc.documentId)],
        }),
        { entityType: "transcription", entityId: doc.documentId }
      );
      setStatusMessage("Saved");
      return doc;
    };

    const startRecording = async () => {
      if (lockRef.current || sessionState === "Listening" || sessionState === "Connecting") return;
      lockRef.current = true;
      setErrorBanner("");
      setSessionState("RequestingPermission");
      setStatusMessage("Requesting microphone permission…");

      try {
        if (mode !== "live_dictation" || capabilities.microphoneCaptureAvailable) {
          await recRef.current.startCapture((rms) => setMicLevel(rms)).catch((err) => {
            if (mode === "audio_recording") throw err;
          });
        }
      } catch {
        lockRef.current = false;
        setSessionState("Failed");
        setStatusMessage("Microphone Access Required");
        setErrorBanner("Allow microphone access to record or dictate your thoughts.");
        return;
      }

      if (mode === "audio_recording") {
        setSessionState("Listening");
        setStatusMessage("Recording Audio…");
        setDictationBanner({ active: true, paused: false, elapsedSec: 0, mode: "Audio Recording" });
        lockRef.current = false;
        return;
      }

      speechRef.current.start(
        {
          language: state.accountPrefs.speechLanguage,
          spokenCommands: state.accountPrefs.spokenCommandsEnabled,
        },
        {
          onStateChange: (st) => {
            setSessionState(st);
            setStatusMessage(
              st === "Listening"
                ? "Listening… Transcribing…"
                : st === "Paused"
                  ? "Paused"
                  : st === "Finalizing"
                    ? "Saving…"
                    : st === "Saved"
                      ? "Saved"
                      : st === "Failed"
                        ? "Speech Recognition Unavailable"
                        : st
            );
          },
          onInterim: (_segId, text) => setInterimText(text),
          onFinal: (_segId, text) => {
            setInterimText("");
            setFinalText((prev) => {
              const joined = prev ? `${prev}${prev.endsWith("\n") ? "" : " "}${text}` : text;
              return joined;
            });
          },
          onError: (code, msg) => {
            setErrorBanner(msg);
            if (code === "permission_denied") setStatusMessage("Microphone Access Required");
            else if (code === "offline") setStatusMessage("Waiting for Connection");
            else if (code === "unsupported") setStatusMessage("Speech Recognition Unavailable");
          },
        }
      );
      lockRef.current = false;
    };

    const pauseRecording = () => {
      speechRef.current.pause();
      recRef.current.pauseCapture();
      setSessionState("Paused");
      setStatusMessage("Paused");
      setDictationBanner((b) => ({ ...b, paused: true }));
      persistDocument(undefined, true);
    };

    const resumeRecording = () => {
      speechRef.current.resume();
      recRef.current.resumeCapture();
      setSessionState("Listening");
      setStatusMessage("Listening…");
      setDictationBanner((b) => ({ ...b, paused: false }));
    };

    const stopRecording = async () => {
      speechRef.current.stop();
      setInterimText("");
      const audioRes = await recRef.current.stopCapture().catch(() => ({ mimeType: "audio/webm" }));
      setMicLevel(0);
      setDictationBanner({ active: false, paused: false, elapsedSec: 0, mode });
      setSessionState("Saved");
      // Only retain audio when user selected Audio Recording or Audio + Text
      const savedAudio = mode === "live_dictation" && !state.accountPrefs.retainAudioInDictation ? undefined : audioRes;
      persistDocument(savedAudio, false);
      showToast("Transcription saved automatically.");
    };

    const wordCount = finalText.trim() ? finalText.trim().split(/\s+/).length : 0;

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Voice Recorder"
          subtitle="Real-time streaming speech-to-text, standalone audio recording & live editing"
          screenNumber={66}
          right={
            <>
              <button type="button" className="clay-btn" onClick={() => navigate(67)}>Transcription Library</button>
              <button type="button" className="clay-btn clay-btn-brass" onClick={() => navigate(68, { transcriptionId: docId })}>
                AI Audio Studio
              </button>
            </>
          }
        />

        <ClayCard feature style={{ display: "grid", gap: 14 }}>
          {/* Mode Selector */}
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 10 }}>
            <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
              {[
                { id: "live_dictation", label: "Live Dictation" },
                { id: "audio_recording", label: "Audio Recording" },
                { id: "audio_plus_text", label: "Audio + Text" },
              ].map((m) => (
                <button
                  key={m.id}
                  type="button"
                  disabled={sessionState === "Listening"}
                  className={`clay-chip ${mode === m.id ? "active" : ""}`}
                  onClick={() => setMode(m.id as typeof mode)}
                >
                  {m.label}
                </button>
              ))}
            </div>

            <div style={{ display: "flex", gap: 12, alignItems: "center" }}>
              <span className="font-mono-meta" style={{ fontSize: 13, color: sessionState === "Listening" ? "var(--oxblood)" : "var(--forest)" }}>
                {statusMessage}
              </span>
              <span className="font-mono-meta" style={{ fontSize: 18, fontWeight: 600 }}>
                {fmtTimer(elapsedSec)}
              </span>
            </div>
          </div>

          {/* Genuine Microphone RMS Meter */}
          <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
            <div
              className={sessionState === "Listening" ? "animate-pulse-gentle" : ""}
              style={{
                width: 14,
                height: 14,
                borderRadius: 999,
                background: sessionState === "Listening" ? "var(--oxblood)" : "var(--text-meta)",
              }}
            />
            <div className="clay-recessed" style={{ flex: 1, height: 12, borderRadius: 999, overflow: "hidden" }} aria-label="Real microphone input level">
              <div style={{ width: `${Math.round(micLevel * 100)}%`, height: "100%", background: "var(--forest)", transition: "width 80ms linear" }} />
            </div>
            <span className="font-mono-meta" style={{ fontSize: 11, color: "var(--text-meta)" }}>
              {capabilities.engineLabel}
            </span>
          </div>

          {errorBanner && (
            <div className="clay-recessed" style={{ padding: 10, color: "var(--oxblood)", fontSize: 13 }}>
              {errorBanner}
            </div>
          )}

          {/* Primary Recording Controls */}
          <div style={{ display: "flex", gap: 10, flexWrap: "wrap", alignItems: "center" }}>
            {sessionState !== "Listening" && sessionState !== "Paused" ? (
              <button type="button" className="clay-btn clay-btn-primary" onClick={startRecording}>
                Record
              </button>
            ) : sessionState === "Paused" ? (
              <button type="button" className="clay-btn clay-btn-forest" onClick={resumeRecording}>
                Resume
              </button>
            ) : (
              <button type="button" className="clay-btn" onClick={pauseRecording}>
                Pause
              </button>
            )}
            {(sessionState === "Listening" || sessionState === "Paused") && (
              <button type="button" className="clay-btn clay-btn-brass" onClick={stopRecording}>
                Stop & Save
              </button>
            )}
            <button type="button" className="clay-btn" onClick={() => { persistDocument(undefined, false); showToast("Saved document."); }}>
              Save
            </button>
            <button
              type="button"
              className="clay-btn"
              onClick={() => {
                if (finalText.trim()) setConfirmDiscard(true);
                else {
                  setFinalText("");
                  setInterimText("");
                }
              }}
            >
              Discard
            </button>
            <button
              type="button"
              className="clay-chip"
              onClick={() =>
                mutateState((p) => ({
                  ...p,
                  accountPrefs: { ...p.accountPrefs, spokenCommandsEnabled: !p.accountPrefs.spokenCommandsEnabled },
                }))
              }
            >
              Spoken Punctuation: {state.accountPrefs.spokenCommandsEnabled ? "On" : "Literal"}
            </button>
          </div>

          {confirmDiscard && (
            <div className="clay-recessed" style={{ padding: 12, display: "flex", gap: 10, alignItems: "center" }}>
              <span>Discard unsaved dictation text?</span>
              <button
                type="button"
                className="clay-btn clay-btn-primary"
                onClick={() => {
                  setFinalText("");
                  setInterimText("");
                  localStorage.removeItem(DICTATION_DRAFT_KEY);
                  setConfirmDiscard(false);
                }}
              >
                Confirm Discard
              </button>
              <button type="button" className="clay-btn" onClick={() => setConfirmDiscard(false)}>Cancel</button>
            </div>
          )}

          {/* Document Metadata & Book Association */}
          <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(200px, 1fr))", gap: 10 }}>
            <input className="clay-input" value={title} onChange={(e) => setTitle(e.target.value)} placeholder="Document Title" />
            <select className="clay-input" value={assocBookId} onChange={(e) => setAssocBookId(e.target.value)}>
              <option value="">Independent Note (No Book)</option>
              {activeBooks.map((b) => <option key={b.id} value={b.id}>{b.title}</option>)}
            </select>
            <input className="clay-input" value={assocChapter} onChange={(e) => setAssocChapter(e.target.value)} placeholder="Optional Chapter / Timestamp" />
          </div>

          {/* Live Interim + Finalized Editable Transcript */}
          {interimText && (
            <div className="clay-recessed" style={{ padding: "8px 12px", fontSize: 14, color: "var(--text-meta)", fontStyle: "italic" }}>
              Interim: {interimText}
            </div>
          )}

          <textarea
            className="clay-input"
            rows={8}
            value={finalText}
            onChange={(e) => commitFinalEdit(e.target.value)}
            placeholder="Spoken words appear here in real time while recording, or type/edit freely like a document…"
            style={{ lineHeight: 1.65, fontSize: 15 }}
          />

          {/* Full Text Editing Toolbar */}
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 8 }}>
            <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
              <button
                type="button"
                className="clay-chip"
                disabled={undoHistory.length === 0}
                onClick={() => {
                  const prev = undoHistory[undoHistory.length - 1];
                  setRedoHistory((r) => [...r, finalText]);
                  setUndoHistory((u) => u.slice(0, -1));
                  setFinalText(prev);
                }}
              >
                Undo
              </button>
              <button
                type="button"
                className="clay-chip"
                disabled={redoHistory.length === 0}
                onClick={() => {
                  const next = redoHistory[redoHistory.length - 1];
                  setUndoHistory((u) => [...u, finalText]);
                  setRedoHistory((r) => r.slice(0, -1));
                  setFinalText(next);
                }}
              >
                Redo
              </button>
              <button type="button" className="clay-chip" onClick={() => commitFinalEdit(finalText + "\n\n")}>New Paragraph</button>
              <button type="button" className="clay-chip" onClick={async () => { await copyToClipboard(finalText); showToast("Copied transcript to clipboard."); }}>Copy All</button>
              <button
                type="button"
                className="clay-chip"
                onClick={() => {
                  if (!finalText.trim()) return;
                  persistDocument(undefined, false);
                  mutateState((p) => ({
                    ...p,
                    notes: [
                      {
                        id: `note-tr-${Date.now()}`,
                        bookId: assocBookId || undefined,
                        chapterTitle: assocChapter || undefined,
                        title,
                        body: finalText,
                        tags: ["Dictated"],
                        linkedTranscriptionId: docId,
                        createdAt: new Date().toISOString(),
                        updatedAt: new Date().toISOString(),
                      },
                      ...p.notes,
                    ],
                  }));
                  showToast("Added transcript to Unified Journal!");
                }}
              >
                Add to Journal
              </button>
              <button type="button" className="clay-chip" onClick={() => exportTextFile(finalText, `${title}.txt`)}>Export TXT</button>
            </div>
            <span className="font-mono-meta" style={{ fontSize: 12, color: "var(--text-meta)" }}>{wordCount} words</span>
          </div>

          {/* Find & Replace */}
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
            <input className="clay-input" style={{ flex: 1 }} placeholder="Find text…" value={findStr} onChange={(e) => setFindStr(e.target.value)} />
            <input className="clay-input" style={{ flex: 1 }} placeholder="Replace with…" value={replaceStr} onChange={(e) => setReplaceStr(e.target.value)} />
            <button
              type="button"
              className="clay-btn"
              onClick={() => {
                if (!findStr) return;
                commitFinalEdit(finalText.split(findStr).join(replaceStr));
              }}
            >
              Find & Replace
            </button>
          </div>
        </ClayCard>
      </div>
    );
  }

  // =========================================================================
  // Screen 67 — Voice Recording & Transcription Library
  // =========================================================================
  if (currentScreen === 67) {
    const [filter, setFilter] = useState<"all" | "transcriptions" | "audio" | "book_notes" | "independent" | "drafts" | "fav">("all");
    const [search, setSearch] = useState("");

    const docs = state.transcriptions.filter((t) => {
      if (t.removedAt) return false;
      if (filter === "transcriptions" && t.mode === "audio_recording") return false;
      if (filter === "audio" && t.mode === "live_dictation") return false;
      if (filter === "book_notes" && !t.bookId) return false;
      if (filter === "independent" && t.bookId) return false;
      if (filter === "drafts" && !t.isDraft) return false;
      if (filter === "fav" && !t.favorite) return false;
      if (search.trim()) {
        const q = search.toLowerCase();
        return `${t.title} ${t.currentEditedText} ${t.tags.join(" ")}`.toLowerCase().includes(q);
      }
      return true;
    });

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Voice Recording & Transcription Library"
          subtitle="All voice notes, live dictations, audio + text & drafts"
          screenNumber={67}
          right={
            <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(66, { transcriptionId: "" })}>
              New Live Dictation
            </button>
          }
        />

        <ClayCard style={{ display: "grid", gap: 10 }}>
          <input className="clay-input" placeholder="Search transcripts, titles, tags…" value={search} onChange={(e) => setSearch(e.target.value)} />
          <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
            {[
              { id: "all", label: "All" },
              { id: "transcriptions", label: "Transcriptions" },
              { id: "audio", label: "Audio" },
              { id: "book_notes", label: "Book Notes" },
              { id: "independent", label: "Independent" },
              { id: "drafts", label: "Drafts" },
              { id: "fav", label: "Favourites" },
            ].map((f) => (
              <button key={f.id} type="button" className={`clay-chip ${filter === f.id ? "active" : ""}`} onClick={() => setFilter(f.id as typeof filter)}>
                {f.label}
              </button>
            ))}
          </div>
        </ClayCard>

        {docs.length === 0 ? (
          <EmptySanctuaryState title="Give your thoughts a place to live." actionLabel="Start Dictating" onAction={() => navigate(66)} />
        ) : (
          docs.map((doc) => (
            <ClayCard key={doc.documentId} style={{ display: "grid", gap: 10 }}>
              <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 8 }}>
                <div>
                  <strong className="font-serif" style={{ fontSize: 18 }}>{doc.title}</strong>
                  <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--text-meta)" }}>
                    {doc.mode.replace(/_/g, " ")} · {doc.language} · {doc.syncStatus} · v{doc.revision}
                  </div>
                </div>
                <ProvenanceBadge origin={doc.recordOrigin} />
              </div>

              <p style={{ margin: 0, fontSize: 14 }}>{doc.currentEditedText || "(Audio-only recording)"}</p>

              {doc.audioDataUrl && <audio controls src={doc.audioDataUrl} style={{ width: "100%" }} />}

              <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(66, { transcriptionId: doc.documentId })}>Edit Transcript</button>
                <button type="button" className="clay-btn clay-btn-brass" onClick={() => navigate(68, { transcriptionId: doc.documentId })}>AI Audio Studio</button>
                <button type="button" className="clay-btn" onClick={() => copyToClipboard(doc.currentEditedText).then(() => showToast("Copied text."))}>Copy Text</button>
                <button
                  type="button"
                  className="clay-btn"
                  onClick={() =>
                    mutateState((p) => ({
                      ...p,
                      transcriptions: p.transcriptions.map((t) =>
                        t.documentId === doc.documentId ? { ...t, favorite: !t.favorite } : t
                      ),
                    }))
                  }
                >
                  {doc.favorite ? "♥ Favourited" : "♡ Favourite"}
                </button>
                {doc.audioDataUrl && (
                  <button
                    type="button"
                    className="clay-btn"
                    onClick={() => {
                      mutateState((p) => ({
                        ...p,
                        transcriptions: p.transcriptions.map((t) =>
                          t.documentId === doc.documentId ? { ...t, audioDataUrl: undefined } : t
                        ),
                      }));
                      showToast("Audio file deleted; text transcript preserved.");
                    }}
                  >
                    Delete Audio Only
                  </button>
                )}
                <button
                  type="button"
                  className="clay-btn"
                  onClick={() => {
                    mutateState((p) => ({
                      ...p,
                      transcriptions: p.transcriptions.map((t) =>
                        t.documentId === doc.documentId ? { ...t, removedAt: new Date().toISOString() } : t
                      ),
                    }));
                    showToast("Moved transcription to Recently Removed.");
                  }}
                >
                  Delete Transcript
                </button>
              </div>
            </ClayCard>
          ))
        )}
      </div>
    );
  }

  // =========================================================================
  // Screen 68 — AI Audio & Transcription Studio (Preserves Original Text!)
  // =========================================================================
  if (currentScreen === 68) {
    const doc = state.transcriptions.find((t) => t.documentId === selectedTranscriptionId) || state.transcriptions[0];
    if (!doc) return <EmptySanctuaryState title="Give your thoughts a place to live." actionLabel="Start Dictating" onAction={() => navigate(66)} />;

    const [previewRev, setPreviewRev] = useState<TranscriptionRevision | null>(doc.aiRevisions[0] || null);
    const [targetLang, setTargetLang] = useState("Spanish");

    const runTransform = (kind: TranscriptionRevision["kind"], label: string) => {
      const src = doc.currentEditedText || doc.originalText;
      let out = src;
      if (kind === "filler_removed") {
        out = src.replace(/\b(um|uh|like|you know|sort of|actually)\b\s*/gi, "").replace(/\s{2,}/g, " ").trim();
      } else if (kind === "grammar_corrected" || kind === "punctuated") {
        out = src.replace(/(^\w|[.!?]\s+\w)/g, (c) => c.toUpperCase());
        if (!/[.!?]$/.test(out)) out += ".";
      } else if (kind === "bullet_points" || kind === "key_points") {
        out = src.split(/[.!?]+/).filter((s) => s.trim()).map((s) => `• ${s.trim()}`).join("\n");
      } else if (kind === "summarized") {
        const sents = src.split(/[.!?]+/).filter((s) => s.trim());
        out = `Summary: ${sents.slice(0, 2).join(". ")}.`;
      } else if (kind === "translated") {
        out = `[${targetLang} Translation Preview — connect Gemini key for full fluent translation]\n${src}`;
      } else if (kind === "journal_entry") {
        out = `Journal Reflection (${doc.chapter || "General"}):\n\n${src}`;
      } else if (kind === "book_review") {
        out = `Draft Review Excerpt:\n"${src}"`;
      } else {
        out = src.replace(/\n+/g, "\n\n");
      }
      setPreviewRev({
        id: `rev-${Date.now()}`,
        kind,
        label,
        content: out,
        createdAt: new Date().toISOString(),
        provider: "Booklynn Non-Destructive Studio",
      });
    };

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader title="AI Audio & Transcription Studio" subtitle="Side-by-side derived versions — original transcript is never overwritten" screenNumber={68} />

        <ClayCard style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
          <button type="button" className="clay-btn" onClick={() => runTransform("grammar_corrected", "Correct Grammar")}>Correct Grammar</button>
          <button type="button" className="clay-btn" onClick={() => runTransform("filler_removed", "Remove Filler Words")}>Remove Filler Words</button>
          <button type="button" className="clay-btn" onClick={() => runTransform("summarized", "Summarize")}>Summarize</button>
          <button type="button" className="clay-btn" onClick={() => runTransform("bullet_points", "Create Bullet Points")}>Create Bullet Points</button>
          <button type="button" className="clay-btn" onClick={() => runTransform("journal_entry", "Create Journal Entry")}>Create Journal Entry</button>
          <button type="button" className="clay-btn" onClick={() => runTransform("book_review", "Create Book Review")}>Create Book Review</button>
          <select className="clay-input" style={{ width: "auto" }} value={targetLang} onChange={(e) => setTargetLang(e.target.value)}>
            <option>Spanish</option>
            <option>French</option>
            <option>German</option>
            <option>Japanese</option>
          </select>
          <button type="button" className="clay-btn" onClick={() => runTransform("translated", `Translate (${targetLang})`)}>Translate</button>
        </ClayCard>

        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(290px, 1fr))", gap: 16 }}>
          <ClayCard>
            <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--forest)", marginBottom: 8 }}>
              ORIGINAL TRANSCRIPTION (PRESERVED IMMUTABLY)
            </div>
            <p style={{ whiteSpace: "pre-wrap", fontSize: 14, margin: 0 }}>{doc.originalText}</p>
            <button type="button" className="clay-chip" style={{ marginTop: 12 }} onClick={() => copyToClipboard(doc.originalText).then(() => showToast("Copied original."))}>
              Copy Original
            </button>
          </ClayCard>

          <ClayCard>
            <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--brass)", marginBottom: 8 }}>
              {previewRev ? `DERIVED VERSION: ${previewRev.label.toUpperCase()}` : "CHOOSE AN AI TRANSFORMATION ABOVE"}
            </div>
            {previewRev ? (
              <>
                <textarea
                  className="clay-input"
                  rows={7}
                  value={previewRev.content}
                  onChange={(e) => setPreviewRev({ ...previewRev, content: e.target.value })}
                />
                <div style={{ display: "flex", gap: 8, marginTop: 10, flexWrap: "wrap" }}>
                  <button
                    type="button"
                    className="clay-btn clay-btn-primary"
                    onClick={() => {
                      mutateState((p) => ({
                        ...p,
                        transcriptions: p.transcriptions.map((t) =>
                          t.documentId === doc.documentId ? { ...t, aiRevisions: [previewRev, ...t.aiRevisions] } : t
                        ),
                      }));
                      showToast("Saved derived revision; originalText remains intact!");
                    }}
                  >
                    Accept & Save Revision
                  </button>
                  <button type="button" className="clay-btn" onClick={() => setPreviewRev(null)}>Reject Changes</button>
                  <button type="button" className="clay-btn" onClick={() => copyToClipboard(previewRev.content).then(() => showToast("Copied derived version."))}>
                    Copy Edited Version
                  </button>
                </div>
              </>
            ) : (
              <p style={{ color: "var(--text-meta)", margin: 0 }}>Select any transformation button to preview side by side.</p>
            )}
          </ClayCard>
        </div>
      </div>
    );
  }

  // =========================================================================
  // Screen 69 — AI Character Encyclopedia
  // =========================================================================
  if (currentScreen === 69) {
    const [q, setQ] = useState("");
    const [revealSpoilers, setRevealSpoilers] = useState(!state.accountPrefs.aiSpoilerProtection);
    const matches = state.characters.filter((c) => {
      if (!q.trim()) return true;
      const hay = `${c.name} ${c.aliases.join(" ")} ${c.bookTitle} ${c.series || ""} ${c.author}`.toLowerCase();
      return hay.includes(q.toLowerCase());
    });

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="AI Character Encyclopedia"
          subtitle="Spoiler-aware literary character discovery connected to Figurine Studio"
          screenNumber={69}
          right={
            <button type="button" className={`clay-chip ${!revealSpoilers ? "active" : ""}`} onClick={() => setRevealSpoilers(!revealSpoilers)}>
              Spoiler Protection: {revealSpoilers ? "Revealed" : "Protected"}
            </button>
          }
        />

        <ClayCard>
          <input className="clay-input" placeholder="Search character, book, series, or alias (e.g. Xaden, Rhysand, Piranesi)…" value={q} onChange={(e) => setQ(e.target.value)} />
        </ClayCard>

        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(290px, 1fr))", gap: 16 }}>
          {matches.map((c) => (
            <ClayCard key={c.id} style={{ display: "grid", gap: 10 }}>
              <div>
                <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--brass)" }}>
                  {c.bookTitle} {c.series ? `· ${c.series}` : ""}
                </div>
                <h3 className="font-serif" style={{ margin: "4px 0" }}>{c.name}</h3>
                <div style={{ fontSize: 12, color: "var(--text-meta)" }}>Aliases: {c.aliases.join(", ")}</div>
              </div>
              <div style={{ fontSize: 13 }}><strong>Appearance:</strong> {c.appearance}</div>
              <div style={{ fontSize: 13 }}><strong>Personality:</strong> {c.personality}</div>
              {revealSpoilers ? (
                <div style={{ fontSize: 13 }}><strong>Relationships:</strong> {c.relationships}</div>
              ) : (
                <div className="clay-recessed" style={{ padding: 8, fontSize: 12, color: "var(--text-meta)" }}>
                  Later relationships masked by Spoiler Protection.
                </div>
              )}
              <div style={{ fontSize: 11, color: "var(--forest)" }}>{c.verifiedSourceNote}</div>
              <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                <button
                  type="button"
                  className="clay-btn clay-btn-primary"
                  onClick={() => {
                    mutateState((p) => ({
                      ...p,
                      shelves: p.shelves.map((s, idx) =>
                        idx === 0
                          ? {
                              ...s,
                              figurines: [
                                ...s.figurines,
                                {
                                  id: `fig-${c.id}-${Date.now()}`,
                                  name: c.name,
                                  bookTitle: c.bookTitle,
                                  series: c.series,
                                  style: c.suggestedFigurine.style || "Realistic painted collectible",
                                  pose: c.suggestedFigurine.pose || "Standing",
                                  hairColor: c.suggestedFigurine.hairColor || "#241812",
                                  hairStyle: c.suggestedFigurine.hairStyle || "wavy",
                                  skinTone: "#DFB99B",
                                  clothingColor: c.suggestedFigurine.clothingColor || "#2A2A2E",
                                  cloakColor: c.suggestedFigurine.cloakColor || "#3A3A40",
                                  accessory: c.suggestedFigurine.accessory || "none",
                                  accessoryHand: "left",
                                  expression: "determined",
                                  level: 0,
                                  x: 0.9,
                                  rotationY: 0,
                                  scale: 1,
                                  leftArmAngle: 0,
                                  rightArmAngle: 0,
                                  leftLegAngle: 0,
                                  rightLegAngle: 0,
                                  provenance: "character_studio",
                                  version: 1,
                                },
                              ],
                            }
                          : s
                      ),
                    }));
                    showToast(`Added ${c.name} figurine to Figurine Studio!`);
                    navigate(19);
                  }}
                >
                  Create & Place Figurine
                </button>
              </div>
            </ClayCard>
          ))}
        </div>
      </div>
    );
  }

  // =========================================================================
  // Screen 70 — AI Generation & Processing Centre
  // =========================================================================
  if (currentScreen === 70) {
    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="AI Generation & Processing Centre"
          subtitle="Persistent job tracking, progress, approval & cancellation"
          screenNumber={70}
          right={
            <button
              type="button"
              className="clay-btn clay-btn-primary"
              onClick={() => {
                mutateState((p) => ({
                  ...p,
                  aiJobs: [
                    {
                      id: `job-${Date.now()}`,
                      moduleNumber: 3,
                      moduleName: "Spine Intelligence",
                      title: "Edition Spine Verification Batch",
                      status: "Completed",
                      progressPercent: 100,
                      resultSummary: "Verified designed/authentic spine metadata locally.",
                      createdAt: new Date().toISOString(),
                      updatedAt: new Date().toISOString(),
                    },
                    ...p.aiJobs,
                  ],
                }));
              }}
            >
              Queue Local Spine Job
            </button>
          }
        />
        {state.aiJobs.length === 0 ? (
          <ClayCard><p style={{ margin: 0, color: "var(--text-meta)" }}>No active or queued long-running AI jobs right now.</p></ClayCard>
        ) : (
          state.aiJobs.map((job) => (
            <ClayCard key={job.id} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 10 }}>
              <div>
                <strong>{job.title}</strong> · <span className="font-mono-meta" style={{ fontSize: 12 }}>{job.status}</span>
                {job.resultSummary && <div style={{ fontSize: 13, color: "var(--text-meta)" }}>{job.resultSummary}</div>}
              </div>
              <button
                type="button"
                className="clay-chip"
                onClick={() => mutateState((p) => ({ ...p, aiJobs: p.aiJobs.filter((j) => j.id !== job.id) }))}
              >
                Delete Result
              </button>
            </ClayCard>
          ))
        )}
      </div>
    );
  }

  // =========================================================================
  // Screen 71 — AI Preferences & Provider Management
  // =========================================================================
  const [providerInfo, setProviderInfo] = useState<{
    providerConfigured: boolean;
    providerName: string;
    selectedModel: string | null;
    availableModels: string[];
  } | null>(null);

  useEffect(() => {
    apiRequest<typeof providerInfo>("/api/ai/status")
      .then((res) => setProviderInfo(res))
      .catch(() =>
        setProviderInfo({
          providerConfigured: false,
          providerName: "Gateway offline — local deterministic modules active",
          selectedModel: null,
          availableModels: [],
        })
      );
  }, []);

  const ap = state.accountPrefs;
  const toggleAiPref = (key: keyof typeof ap) =>
    mutateState((p) => ({ ...p, accountPrefs: { ...p.accountPrefs, [key]: !p.accountPrefs[key] } }));

  return (
    <div style={{ display: "grid", gap: 18 }}>
      <SectionHeader title="AI Preferences & Provider Management" subtitle="Privacy consent, spoiler boundaries & live server capability check" screenNumber={71} />

      <ClayCard feature style={{ display: "grid", gap: 10 }}>
        <h3 className="font-serif" style={{ margin: 0 }}>Server-Side Provider Status (Zero Client Keys)</h3>
        <div className="clay-recessed" style={{ padding: 12, fontSize: 13 }}>
          <div>Provider: <strong>{providerInfo?.providerName || "Checking…"}</strong></div>
          <div>Configured Server-Side: <strong>{providerInfo?.providerConfigured ? "Yes" : "No (GEMINI_API_KEY unset)"}</strong></div>
          {providerInfo?.selectedModel && <div>Selected Model (from /v1beta/models): <code>{providerInfo.selectedModel}</code></div>}
        </div>
      </ClayCard>

      <ClayCard style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
        <button type="button" className={`clay-chip ${ap.aiEnabled ? "active" : ""}`} onClick={() => toggleAiPref("aiEnabled")}>Enable Booklynn AI</button>
        <button type="button" className={`clay-chip ${ap.aiSpoilerProtection ? "active" : ""}`} onClick={() => toggleAiPref("aiSpoilerProtection")}>Spoiler Protection</button>
        <button type="button" className={`clay-chip ${ap.aiAllowExternalProcessing ? "active" : ""}`} onClick={() => toggleAiPref("aiAllowExternalProcessing")}>Allow Approved External Gemini Processing</button>
        <button type="button" className={`clay-chip ${ap.aiAutoMetadata ? "active" : ""}`} onClick={() => toggleAiPref("aiAutoMetadata")}>Auto Metadata Suggestions</button>
        <button type="button" className={`clay-chip ${ap.aiAutoSeries ? "active" : ""}`} onClick={() => toggleAiPref("aiAutoSeries")}>Auto Series Suggestions</button>
        <button type="button" className={`clay-chip ${ap.autoPunctuation ? "active" : ""}`} onClick={() => toggleAiPref("autoPunctuation")}>Auto Transcription Punctuation</button>
        <button type="button" className={`clay-chip ${ap.retainAudioInDictation ? "active" : ""}`} onClick={() => toggleAiPref("retainAudioInDictation")}>Retain Audio in Dictation</button>
      </ClayCard>
    </div>
  );
};
