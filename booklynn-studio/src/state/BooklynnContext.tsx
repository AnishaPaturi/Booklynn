import React, { createContext, useContext, useEffect, useMemo, useRef, useState } from "react";
import {
  DEFAULT_ACCOUNT_PREFS,
  DEFAULT_READER_PREFS,
  DEFAULT_SANCTUARY,
  SAMPLE_ACHIEVEMENTS,
  SAMPLE_BOOKMARKS,
  SAMPLE_BOOKS,
  SAMPLE_CHARACTERS,
  SAMPLE_CLUBS,
  SAMPLE_GOALS,
  SAMPLE_HIGHLIGHTS,
  SAMPLE_HISTORY,
  SAMPLE_NOTES,
  SAMPLE_NOTIFICATIONS,
  SAMPLE_REVIEWS,
  SAMPLE_SESSIONS,
  SAMPLE_SHELVES,
  SAMPLE_SOCIAL,
  SAMPLE_TRANSCRIPTIONS,
  SAMPLE_USER,
  SAMPLE_WIDGETS,
} from "../models/sampleData";
import type {
  AccountPreferences,
  AchievementRecord,
  AiJobRecord,
  BookClub,
  BookmarkRecord,
  BookshelfRecord,
  FigurineConfig,
  FolderScanItem,
  HighlightRecord,
  IllustratedReviewRecord,
  JournalNoteRecord,
  LiteraryCharacterProfile,
  NotificationItem,
  PersonalBook,
  ReaderPreferences,
  ReadingGoal,
  ReadingHistoryEvent,
  ReadingSessionRecord,
  SanctuaryConfig,
  SocialReaderProfile,
  SyncOperation,
  SyncState,
  TranscriptionDocument,
  UserAccount,
  WidgetConfig,
} from "../models/types";
import { evaluateAchievements, computeAnalyticsSummary } from "../core/analyticsEngine";
import { enqueueSyncOp, loadPendingOutbox, savePendingOutbox, computeSyncStatusLabel } from "../core/syncEngine";
import { apiRequest, getAuthToken, setAuthToken } from "../api/client";

const STATE_STORAGE_KEY = "booklynn.studio.state.v1";

export interface PersistedWorkspaceState {
  user: UserAccount;
  isAuthenticated: boolean;
  isSampleSession: boolean;
  books: PersonalBook[];
  shelves: BookshelfRecord[];
  bookmarks: BookmarkRecord[];
  highlights: HighlightRecord[];
  notes: JournalNoteRecord[];
  reviews: IllustratedReviewRecord[];
  transcriptions: TranscriptionDocument[];
  sessions: ReadingSessionRecord[];
  history: ReadingHistoryEvent[];
  goals: ReadingGoal[];
  achievements: AchievementRecord[];
  notifications: NotificationItem[];
  characters: LiteraryCharacterProfile[];
  socialProfiles: SocialReaderProfile[];
  clubs: BookClub[];
  widgets: WidgetConfig[];
  aiJobs: AiJobRecord[];
  sanctuary: SanctuaryConfig;
  readerPrefs: ReaderPreferences;
  accountPrefs: AccountPreferences;
  serverRevision: number;
}

function buildInitialState(): PersistedWorkspaceState {
  try {
    const raw = localStorage.getItem(STATE_STORAGE_KEY);
    if (raw) {
      return JSON.parse(raw) as PersistedWorkspaceState;
    }
  } catch {
    // ignore corrupted local cache
  }
  return {
    user: SAMPLE_USER,
    isAuthenticated: false,
    isSampleSession: true,
    books: SAMPLE_BOOKS,
    shelves: SAMPLE_SHELVES,
    bookmarks: SAMPLE_BOOKMARKS,
    highlights: SAMPLE_HIGHLIGHTS,
    notes: SAMPLE_NOTES,
    reviews: SAMPLE_REVIEWS,
    transcriptions: SAMPLE_TRANSCRIPTIONS,
    sessions: SAMPLE_SESSIONS,
    history: SAMPLE_HISTORY,
    goals: SAMPLE_GOALS,
    achievements: SAMPLE_ACHIEVEMENTS,
    notifications: SAMPLE_NOTIFICATIONS,
    characters: SAMPLE_CHARACTERS,
    socialProfiles: SAMPLE_SOCIAL,
    clubs: SAMPLE_CLUBS,
    widgets: SAMPLE_WIDGETS,
    aiJobs: [],
    sanctuary: DEFAULT_SANCTUARY,
    readerPrefs: DEFAULT_READER_PREFS,
    accountPrefs: DEFAULT_ACCOUNT_PREFS,
    serverRevision: 0,
  };
}

export interface ActiveAudioPlayback {
  bookId: string;
  playing: boolean;
  trackIndex: number;
  positionSec: number;
  speed: number;
  sleepTimerMinutes: number | null;
}

export interface ActiveDictationBanner {
  active: boolean;
  paused: boolean;
  elapsedSec: number;
  mode: string;
}

interface BooklynnContextValue {
  state: PersistedWorkspaceState;
  currentScreen: number;
  selectedBookId: string;
  selectedShelfId: string;
  selectedTranscriptionId: string;
  pendingScanItems: FolderScanItem[];
  pendingScanFolderName: string;
  syncState: SyncState;
  pendingOps: SyncOperation[];
  online: boolean;
  dark: boolean;
  audioPlayback: ActiveAudioPlayback | null;
  dictationBanner: ActiveDictationBanner;
  recentCinematicAchievement: AchievementRecord | null;
  toastMessage: string;
  navigate: (screenNumber: number, opts?: { bookId?: string; shelfId?: string; transcriptionId?: string }) => void;
  setSelectedBookId: (id: string) => void;
  setSelectedShelfId: (id: string) => void;
  setSelectedTranscriptionId: (id: string) => void;
  setPendingScan: (folderName: string, items: FolderScanItem[]) => void;
  mutateState: (
    updater: (prev: PersistedWorkspaceState) => PersistedWorkspaceState,
    syncMeta?: { entityType: string; entityId: string; action?: "upsert" | "delete" }
  ) => void;
  syncNow: () => Promise<void>;
  dismissAchievementCinematic: () => void;
  setAudioPlayback: React.Dispatch<React.SetStateAction<ActiveAudioPlayback | null>>;
  setDictationBanner: React.Dispatch<React.SetStateAction<ActiveDictationBanner>>;
  showToast: (msg: string) => void;
  resetDemoWorkspace: () => void;
  logout: () => void;
}

const BooklynnContext = createContext<BooklynnContextValue | null>(null);

export const BooklynnProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [state, setState] = useState<PersistedWorkspaceState>(buildInitialState);
  const [currentScreen, setCurrentScreen] = useState<number>(() => {
    const init = buildInitialState();
    if (!init.isAuthenticated) return 1; // Screen 1 Splash
    return init.user.onboardingComplete ? 6 : 4;
  });
  const [selectedBookId, setSelectedBookId] = useState<string>(state.books[1]?.id || state.books[0]?.id || "");
  const [selectedShelfId, setSelectedShelfId] = useState<string>(state.shelves[0]?.id || "");
  const [selectedTranscriptionId, setSelectedTranscriptionId] = useState<string>(
    state.transcriptions[0]?.documentId || ""
  );
  const [pendingScanItems, setPendingScanItems] = useState<FolderScanItem[]>([]);
  const [pendingScanFolderName, setPendingScanFolderName] = useState<string>("");
  const [pendingOps, setPendingOps] = useState<SyncOperation[]>(loadPendingOutbox);
  const [online, setOnline] = useState<boolean>(typeof navigator !== "undefined" ? navigator.onLine : true);
  const [saving, setSaving] = useState(false);
  const [syncFailed, setSyncFailed] = useState(false);
  const [conflictCount, setConflictCount] = useState(0);
  const [audioPlayback, setAudioPlayback] = useState<ActiveAudioPlayback | null>({
    bookId: "book-piranesi",
    playing: false,
    trackIndex: 1,
    positionSec: 11590,
    speed: 1.5,
    sleepTimerMinutes: null,
  });
  const [dictationBanner, setDictationBanner] = useState<ActiveDictationBanner>({
    active: false,
    paused: false,
    elapsedSec: 0,
    mode: "Live Dictation",
  });
  const [recentCinematicAchievement, setRecentCinematicAchievement] = useState<AchievementRecord | null>(null);
  const [toastMessage, setToastMessage] = useState("");
  const toastTimer = useRef<number | null>(null);

  const showToast = (msg: string) => {
    setToastMessage(msg);
    if (toastTimer.current) clearTimeout(toastTimer.current);
    toastTimer.current = window.setTimeout(() => setToastMessage(""), 3400);
  };

  useEffect(() => {
    const onOnline = () => setOnline(true);
    const onOffline = () => setOnline(false);
    window.addEventListener("online", onOnline);
    window.addEventListener("offline", onOffline);
    return () => {
      window.removeEventListener("online", onOnline);
      window.removeEventListener("offline", onOffline);
    };
  }, []);

  // Persist workspace locally on change
  useEffect(() => {
    try {
      localStorage.setItem(STATE_STORAGE_KEY, JSON.stringify(state));
    } catch {
      // ignore quota
    }
  }, [state]);

  // Apply theme, contrast, text scaling, reduced motion to document root
  const dark =
    state.accountPrefs.themePreference === "dark" ||
    (state.accountPrefs.themePreference === "system" &&
      typeof window !== "undefined" &&
      window.matchMedia?.("(prefers-color-scheme: dark)").matches) ||
    (state.accountPrefs.themePreference === "scheduled" && new Date().getHours() >= 19);

  useEffect(() => {
    const root = document.documentElement;
    root.setAttribute("data-theme", dark ? "dark" : "light");
    root.setAttribute("data-contrast", state.accountPrefs.highContrast ? "high" : "normal");
    root.setAttribute("data-reduced-motion", state.accountPrefs.reducedMotion ? "true" : "false");
    root.style.setProperty("--scale-text", state.accountPrefs.largeText ? "1.14" : "1");
  }, [dark, state.accountPrefs.highContrast, state.accountPrefs.reducedMotion, state.accountPrefs.largeText]);

  const navigate = (
    screenNumber: number,
    opts?: { bookId?: string; shelfId?: string; transcriptionId?: string }
  ) => {
    if (opts?.bookId) setSelectedBookId(opts.bookId);
    if (opts?.shelfId) setSelectedShelfId(opts.shelfId);
    if (opts?.transcriptionId) setSelectedTranscriptionId(opts.transcriptionId);
    setCurrentScreen(screenNumber);
    window.scrollTo({ top: 0, behavior: state.accountPrefs.reducedMotion ? "auto" : "smooth" });
  };

  const mutateState = (
    updater: (prev: PersistedWorkspaceState) => PersistedWorkspaceState,
    syncMeta?: { entityType: string; entityId: string; action?: "upsert" | "delete" }
  ) => {
    setState((prev) => {
      const next = updater(prev);
      const summary = computeAnalyticsSummary(next.books, next.sessions, next.accountPrefs.annualBookGoal);
      const updatedAchievements = evaluateAchievements(
        next.achievements,
        next.books,
        next.sessions,
        summary.currentStreakDays
      );
      const newlyUnlocked = updatedAchievements.find(
        (a, idx) => a.unlocked && !prev.achievements[idx]?.unlocked
      );
      if (newlyUnlocked) {
        setTimeout(() => setRecentCinematicAchievement(newlyUnlocked), 180);
      }

      const finalState: PersistedWorkspaceState = {
        ...next,
        achievements: updatedAchievements,
        sanctuary: {
          ...next.sanctuary,
          plantStage: summary.plantStage,
        },
      };

      if (syncMeta) {
        const ops = enqueueSyncOp(
          syncMeta.entityType,
          syncMeta.entityId,
          syncMeta.action || "upsert",
          finalState.serverRevision + 1,
          { updatedAt: new Date().toISOString() }
        );
        setPendingOps(ops);
      }
      return finalState;
    });
  };

  const syncNow = async () => {
    if (!online) {
      showToast("Waiting for connection. Local changes remain safe.");
      return;
    }
    const token = getAuthToken();
    if (!token) {
      // Local-only / demo mode without server JWT
      savePendingOutbox([]);
      setPendingOps([]);
      setSyncFailed(false);
      showToast("Saved locally on this device.");
      return;
    }
    setSaving(true);
    setSyncFailed(false);
    try {
      const res = await apiRequest<{ revision: number }>("/api/sync/push", {
        method: "POST",
        body: {
          opId: pendingOps[0]?.opId || `sync-${Date.now()}`,
          baseRevision: state.serverRevision,
          data: {
            booksCount: state.books.length,
            shelvesCount: state.shelves.length,
            transcriptionsCount: state.transcriptions.length,
            updatedAt: new Date().toISOString(),
          },
        },
      });
      setState((p) => ({ ...p, serverRevision: res.revision }));
      savePendingOutbox([]);
      setPendingOps([]);
      setConflictCount(0);
      showToast("Synced with Booklynn Gateway.");
    } catch (err) {
      const e = err as { status?: number };
      if (e.status === 409) {
        setConflictCount((c) => c + 1);
        showToast("Sync conflict detected — review in Backup & Recovery.");
      } else {
        setSyncFailed(true);
        showToast("Sync failed; changes remain queued locally.");
      }
    } finally {
      setSaving(false);
    }
  };

  const syncState = useMemo(
    () => computeSyncStatusLabel(online, saving, pendingOps.length, conflictCount, syncFailed),
    [online, saving, pendingOps.length, conflictCount, syncFailed]
  );

  const resetDemoWorkspace = () => {
    localStorage.removeItem(STATE_STORAGE_KEY);
    savePendingOutbox([]);
    setPendingOps([]);
    const fresh = buildInitialState();
    setState(fresh);
    setCurrentScreen(6);
    showToast("Sample sanctuary restored.");
  };

  const logout = () => {
    setAuthToken("");
    setState((p) => ({ ...p, isAuthenticated: false }));
    setCurrentScreen(3);
  };

  return (
    <BooklynnContext.Provider
      value={{
        state,
        currentScreen,
        selectedBookId,
        selectedShelfId,
        selectedTranscriptionId,
        pendingScanItems,
        pendingScanFolderName,
        syncState,
        pendingOps,
        online,
        dark,
        audioPlayback,
        dictationBanner,
        recentCinematicAchievement,
        toastMessage,
        navigate,
        setSelectedBookId,
        setSelectedShelfId,
        setSelectedTranscriptionId,
        setPendingScan: (folderName, items) => {
          setPendingScanFolderName(folderName);
          setPendingScanItems(items);
        },
        mutateState,
        syncNow,
        dismissAchievementCinematic: () => setRecentCinematicAchievement(null),
        setAudioPlayback,
        setDictationBanner,
        showToast,
        resetDemoWorkspace,
        logout,
      }}
    >
      {children}
    </BooklynnContext.Provider>
  );
};

export function useBooklynn(): BooklynnContextValue {
  const ctx = useContext(BooklynnContext);
  if (!ctx) throw new Error("useBooklynn must be used inside BooklynnProvider");
  return ctx;
}
