import React, { useCallback, useEffect, useRef, useState } from "react";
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
import { api } from "../api";
import { palette } from "../model";
import { Jacket } from "../library/Volume";
import { duration, progress, type Book } from "../library/model";
import { ambientAudio } from "./ambientAudio";
import { estimateRemainingReading } from "./readingMath";
import type { ReadingSessionRecord } from "./types";

type SessionStats = {
  totalActiveSeconds: number;
  totalPagesRead: number;
  totalChaptersCompleted: number;
  completedSessions: number;
  averagePagesPerHour: number;
  hasObservedSpeed: boolean;
};

type Props = {
  token: string;
  dark: boolean;
  books: Book[];
  selectedBook?: Book;
  hapticEnabled: boolean;
  onRefreshLibrary: () => Promise<void>;
  onTriggerComplete: (book: Book) => void;
  onTriggerDnf: (book: Book) => void;
  onOpenBookJournal: (book: Book) => void;
};

export function ReadingSessionsScreen({
  token,
  dark,
  books,
  selectedBook,
  hapticEnabled,
  onRefreshLibrary,
  onTriggerComplete,
  onTriggerDnf,
  onOpenBookJournal,
}: Props) {
  const c = palette(dark);
  const { width } = useWindowDimensions();
  const wide = width >= 860;

  const activeBooks = books.filter((b) => b.readingStatus === "CURRENTLY_READING");
  const [bookId, setBookId] = useState(
    selectedBook?.id || activeBooks[0]?.id || books[0]?.id || "",
  );
  const focusBook = books.find((b) => b.id === bookId) || activeBooks[0] || books[0];

  const [sessions, setSessions] = useState<ReadingSessionRecord[]>([]);
  const [stats, setStats] = useState<SessionStats | null>(null);
  const [loading, setLoading] = useState(true);
  const [notice, setNotice] = useState("");

  // Focus timer (timestamp-based so backgrounding never drifts)
  const [timerMinutes, setTimerMinutes] = useState(25);
  const [customMinutes, setCustomMinutes] = useState("25");
  const [timerStatus, setTimerStatus] = useState<
    "idle" | "running" | "paused" | "finished"
  >("idle");
  const [remainingSec, setRemainingSec] = useState(25 * 60);
  const [breakReminders, setBreakReminders] = useState(true);
  const timerTargetEndRef = useRef<number>(0);

  // Manual Physical-Book Progress / Correction form
  const [manualPage, setManualPage] = useState(
    focusBook?.currentPage ? String(focusBook.currentPage) : "",
  );
  const [manualTotal, setManualTotal] = useState(
    focusBook?.totalPages ? String(focusBook.totalPages) : "",
  );
  const [manualChapter, setManualChapter] = useState(
    focusBook?.details.chapter || "",
  );
  const [manualMinutes, setManualMinutes] = useState("20");
  const [manualDate, setManualDate] = useState(
    new Date().toISOString().slice(0, 10),
  );
  const [manualNote, setManualNote] = useState("");
  const [isCorrectionOnly, setIsCorrectionOnly] = useState(false);
  const [savingManual, setSavingManual] = useState(false);

  // Session correction modal
  const [editingSession, setEditingSession] = useState<ReadingSessionRecord | null>(
    null,
  );
  const [editMinutes, setEditMinutes] = useState("");
  const [editPages, setEditPages] = useState("");
  const [editNote, setEditNote] = useState("");

  useEffect(() => {
    if (focusBook) {
      setManualPage(focusBook.currentPage ? String(focusBook.currentPage) : "0");
      setManualTotal(focusBook.totalPages ? String(focusBook.totalPages) : "");
      setManualChapter(focusBook.details.chapter || "");
    }
  }, [focusBook]);

  const loadSessions = useCallback(async () => {
    setLoading(true);
    try {
      const [list, st] = await Promise.all([
        api<ReadingSessionRecord[]>("/reading-sessions", token),
        api<SessionStats>("/reading-sessions/stats", token),
      ]);
      setSessions(list);
      setStats(st);
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not load sessions.");
    } finally {
      setLoading(false);
    }
  }, [token]);

  useEffect(() => {
    void loadSessions();
  }, [loadSessions]);

  // Focus timer ticker
  useEffect(() => {
    if (timerStatus !== "running") return;
    const iv = setInterval(() => {
      const left = Math.max(
        0,
        Math.round((timerTargetEndRef.current - Date.now()) / 1000),
      );
      setRemainingSec(left);
      if (left <= 0) {
        setTimerStatus("finished");
        ambientAudio.playPageTurnSound(true);
        ambientAudio.triggerHaptic(hapticEnabled, "success");
      }
    }, 500);
    return () => clearInterval(iv);
  }, [timerStatus, hapticEnabled]);

  function startFocusTimer(mins = timerMinutes) {
    const safeM = Math.max(1, Math.min(240, mins));
    setTimerMinutes(safeM);
    setRemainingSec(safeM * 60);
    timerTargetEndRef.current = Date.now() + safeM * 60 * 1000;
    setTimerStatus("running");
  }

  function pauseFocusTimer() {
    const left = Math.max(0, Math.round((timerTargetEndRef.current - Date.now()) / 1000));
    setRemainingSec(left);
    setTimerStatus("paused");
  }

  function resumeFocusTimer() {
    timerTargetEndRef.current = Date.now() + remainingSec * 1000;
    setTimerStatus("running");
  }

  function extendFocusTimer(extraMin: number) {
    const nextSec = remainingSec + extraMin * 60;
    setRemainingSec(nextSec);
    if (timerStatus === "running") {
      timerTargetEndRef.current += extraMin * 60 * 1000;
    }
  }

  async function submitManualProgress() {
    if (!focusBook || savingManual) return;
    setSavingManual(true);
    setNotice("");
    try {
      const cur = Number(manualPage) || 0;
      const tot = manualTotal.trim() ? Number(manualTotal) : undefined;
      await api("/reading-sessions/manual", token, {
        bookId: focusBook.id,
        currentPage: cur,
        totalPages: tot,
        currentChapter: manualChapter.trim() || undefined,
        durationMinutes: isCorrectionOnly ? 0 : Math.max(0, Number(manualMinutes) || 0),
        readingDate: manualDate,
        note: manualNote.trim() || undefined,
        isCorrectionOnly,
        timezone: Intl.DateTimeFormat().resolvedOptions().timeZone,
        clientId: randomUUID(),
      });
      setManualNote("");
      await onRefreshLibrary();
      await loadSessions();
      setNotice(
        isCorrectionOnly
          ? `Corrected page position to ${cur} without logging artificial reading activity.`
          : `Logged physical reading session for “${focusBook.title}”.`,
      );
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not save progress.");
    } finally {
      setSavingManual(false);
    }
  }

  async function saveSessionCorrection() {
    if (!editingSession) return;
    try {
      await api(
        `/reading-sessions/${editingSession.id}`,
        token,
        {
          activeSeconds: Math.max(0, (Number(editMinutes) || 0) * 60),
          pagesRead: Math.max(0, Number(editPages) || 0),
          note: editNote,
        },
        undefined,
        false,
        "PATCH",
      );
      setEditingSession(null);
      await loadSessions();
      setNotice("Session record corrected.");
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not update session.");
    }
  }

  const bookSessions = focusBook
    ? sessions.filter((s) => s.book_id === focusBook.id)
    : [];
  const activeSession =
    sessions.find((s) => s.session_status === "ACTIVE" || s.session_status === "PAUSED") ||
    bookSessions[0];
  const pct = focusBook ? progress(focusBook) : 0;
  const est = focusBook
    ? estimateRemainingReading(
        sessions,
        focusBook.id,
        pct,
        1500,
        Math.max(0, ((focusBook.totalPages || 300) - (focusBook.currentPage || 0)) * 275),
        focusBook.totalPages,
        focusBook.currentPage,
      )
    : null;

  const cardStyle = {
    backgroundColor: c.paper,
    borderRadius: 12,
    borderWidth: 1,
    borderColor: c.line,
    padding: 15,
    gap: 10,
  };

  return (
    <View style={{ gap: 15 }}>
      <View>
        <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
          SCREEN 29 · READING SESSIONS, TIMER & PROGRESS
        </Text>
        <Text style={{ fontFamily: "Title", fontSize: 30, color: c.ink }}>
          Reading Sessions & Progress
        </Text>
      </View>

      {!!notice && (
        <Pressable onPress={() => setNotice("")} style={{ padding: 11, backgroundColor: c.well, borderRadius: 8, borderWidth: 1, borderColor: c.brass }}>
          <Text style={{ color: c.ink, fontSize: 13 }}>{notice}</Text>
        </Pressable>
      )}

      {/* Book Selector */}
      {books.length > 0 && (
        <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 7 }}>
          {books.slice(0, 14).map((b) => (
            <Pressable
              key={b.id}
              onPress={() => setBookId(b.id)}
              style={{
                paddingHorizontal: 11,
                paddingVertical: 8,
                borderRadius: 16,
                backgroundColor: focusBook?.id === b.id ? c.accent : c.paper,
                borderWidth: 1,
                borderColor: focusBook?.id === b.id ? c.accent : c.line,
              }}
            >
              <Text style={{ color: focusBook?.id === b.id ? "#fffaf1" : c.ink, fontSize: 12 }}>
                {b.title}
              </Text>
            </Pressable>
          ))}
        </ScrollView>
      )}

      {/* Current Session & Estimates Dashboard */}
      {focusBook && (
        <View style={cardStyle}>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.brass }}>
            READING DASHBOARD · {focusBook.title.toUpperCase()}
          </Text>
          <View style={{ flexDirection: wide ? "row" : "column", gap: 14, alignItems: wide ? "center" : "stretch" }}>
            <View style={{ flexDirection: "row", gap: 12, flex: 1, alignItems: "center" }}>
              <Jacket book={focusBook} token={token} width={64} />
              <View style={{ flex: 1, gap: 4 }}>
                <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>{focusBook.title}</Text>
                <Text style={{ fontFamily: "Body", fontSize: 13, color: c.body }}>
                  {focusBook.details.chapter ? `Chapter ${focusBook.details.chapter}` : "Current position"} · {pct}%
                  {focusBook.totalPages ? ` (${focusBook.currentPage}/${focusBook.totalPages} pages)` : ""}
                </Text>
                <View style={{ height: 6, borderRadius: 4, backgroundColor: c.line }}>
                  <View style={{ width: `${Math.min(100, pct)}%`, height: 6, borderRadius: 4, backgroundColor: c.green }} />
                </View>
              </View>
            </View>
            <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
              <Pressable
                onPress={() => onOpenBookJournal(focusBook)}
                style={{ backgroundColor: c.well, paddingHorizontal: 11, paddingVertical: 8, borderRadius: 8 }}
              >
                <Text style={{ color: c.ink, fontSize: 12 }}>Book Journal</Text>
              </Pressable>
              {focusBook.readingStatus !== "COMPLETED" && (
                <Pressable
                  onPress={() => onTriggerComplete(focusBook)}
                  style={{ backgroundColor: c.green, paddingHorizontal: 11, paddingVertical: 8, borderRadius: 8 }}
                >
                  <Text style={{ color: "#fffaf1", fontSize: 12 }}>Mark Completed</Text>
                </Pressable>
              )}
              {focusBook.readingStatus !== "DNF" && (
                <Pressable
                  onPress={() => onTriggerDnf(focusBook)}
                  style={{ backgroundColor: "#7A2E2422", paddingHorizontal: 11, paddingVertical: 8, borderRadius: 8 }}
                >
                  <Text style={{ color: c.accent, fontSize: 12 }}>DNF</Text>
                </Pressable>
              )}
            </View>
          </View>

          <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 16, paddingTop: 6 }}>
            <View>
              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>LATEST SESSION ACTIVE</Text>
              <Text style={{ fontFamily: "Title", fontSize: 19, color: c.ink }}>
                {activeSession ? duration(activeSession.active_seconds) : "0m"}
              </Text>
            </View>
            <View>
              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>OBSERVED SPEED</Text>
              <Text style={{ fontFamily: "Title", fontSize: 19, color: c.ink }}>
                {stats?.hasObservedSpeed ? `${stats.averagePagesPerHour} pg/hr` : "Insufficient history"}
              </Text>
            </View>
            <View>
              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>EST. CHAPTER TIME LEFT</Text>
              <Text style={{ fontFamily: "Title", fontSize: 19, color: c.ink }}>
                {est?.chapterMinutesLeft != null ? `~${est.chapterMinutesLeft} min (Est.)` : "Unavailable"}
              </Text>
            </View>
            <View>
              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>EST. BOOK REMAINING</Text>
              <Text style={{ fontFamily: "Title", fontSize: 19, color: c.ink }}>
                {est?.bookMinutesLeft != null
                  ? `~${duration(est.bookMinutesLeft * 60)} (Est.)${est.estimatedCompletionDate ? ` · ${est.estimatedCompletionDate}` : ""}`
                  : "Needs more reading data"}
              </Text>
            </View>
          </View>
        </View>
      )}

      {/* Focus Reading Timer */}
      <View style={cardStyle}>
        <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
          FOCUS READING TIMER (TIMESTAMP-BASED · DOES NOT FABRICATE UNATTENDED READING)
        </Text>
        <Text style={{ fontFamily: "Title", fontSize: 38, color: timerStatus === "finished" ? c.green : c.ink }}>
          {duration(remainingSec)}
        </Text>
        <View style={{ flexDirection: "row", gap: 7, flexWrap: "wrap", alignItems: "center" }}>
          {[15, 25, 45, 60].map((m) => (
            <Pressable
              key={m}
              disabled={timerStatus === "running"}
              onPress={() => {
                setTimerMinutes(m);
                setCustomMinutes(String(m));
                setRemainingSec(m * 60);
              }}
              style={{
                paddingHorizontal: 11,
                paddingVertical: 7,
                borderRadius: 8,
                backgroundColor: timerMinutes === m ? c.accent : c.well,
              }}
            >
              <Text style={{ color: timerMinutes === m ? "#fff" : c.ink, fontSize: 12 }}>{m}m</Text>
            </Pressable>
          ))}
          <TextInput
            value={customMinutes}
            onChangeText={(v) => {
              setCustomMinutes(v);
              const n = Number(v);
              if (n > 0 && n <= 240 && timerStatus === "idle") {
                setTimerMinutes(n);
                setRemainingSec(n * 60);
              }
            }}
            keyboardType="numeric"
            style={{ width: 62, backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 7, padding: 7, color: c.ink, textAlign: "center" }}
          />
          <Pressable
            onPress={() => setBreakReminders(!breakReminders)}
            style={{ paddingHorizontal: 10, paddingVertical: 7, borderRadius: 8, backgroundColor: breakReminders ? c.green : c.well }}
          >
            <Text style={{ color: breakReminders ? "#fff" : c.ink, fontSize: 12 }}>
              Break Reminder: {breakReminders ? "On" : "Off"}
            </Text>
          </Pressable>
        </View>
        <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
          {timerStatus === "idle" || timerStatus === "finished" ? (
            <Pressable onPress={() => startFocusTimer(timerMinutes)} style={{ backgroundColor: c.accent, paddingHorizontal: 15, paddingVertical: 10, borderRadius: 9 }}>
              <Text style={{ color: "#fffaf1", fontWeight: "600" }}>Start Focus Timer</Text>
            </Pressable>
          ) : timerStatus === "running" ? (
            <Pressable onPress={pauseFocusTimer} style={{ backgroundColor: c.brass, paddingHorizontal: 15, paddingVertical: 10, borderRadius: 9 }}>
              <Text style={{ color: "#241812", fontWeight: "600" }}>Pause</Text>
            </Pressable>
          ) : (
            <Pressable onPress={resumeFocusTimer} style={{ backgroundColor: c.green, paddingHorizontal: 15, paddingVertical: 10, borderRadius: 9 }}>
              <Text style={{ color: "#fffaf1", fontWeight: "600" }}>Resume</Text>
            </Pressable>
          )}
          {(timerStatus === "running" || timerStatus === "paused") && (
            <>
              <Pressable onPress={() => extendFocusTimer(5)} style={{ backgroundColor: c.well, paddingHorizontal: 12, paddingVertical: 10, borderRadius: 9 }}>
                <Text style={{ color: c.ink }}>+5 min</Text>
              </Pressable>
              <Pressable
                onPress={() => {
                  setTimerStatus("idle");
                  setRemainingSec(timerMinutes * 60);
                }}
                style={{ backgroundColor: "#7A2E2422", paddingHorizontal: 12, paddingVertical: 10, borderRadius: 9 }}
              >
                <Text style={{ color: c.accent }}>Cancel</Text>
              </Pressable>
            </>
          )}
        </View>
        {timerStatus === "finished" && (
          <Text style={{ color: c.green, fontFamily: "Body", fontSize: 13 }}>
            Focus session complete!{breakReminders ? " Take a short stretch and rest your eyes." : ""}
          </Text>
        )}
      </View>

      {/* Manual Physical-Book Progress & Session Logger */}
      {focusBook && (
        <View style={cardStyle}>
          <Text style={{ fontFamily: "Title", fontSize: 21, color: c.ink }}>
            Physical Book Progress & Manual Logging
          </Text>
          <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
            <Pressable
              onPress={() => setIsCorrectionOnly(false)}
              style={{ paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8, backgroundColor: !isCorrectionOnly ? c.accent : c.well }}
            >
              <Text style={{ color: !isCorrectionOnly ? "#fff" : c.ink, fontSize: 13 }}>Log New Reading Session</Text>
            </Pressable>
            <Pressable
              onPress={() => setIsCorrectionOnly(true)}
              style={{ paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8, backgroundColor: isCorrectionOnly ? c.accent : c.well }}
            >
              <Text style={{ color: isCorrectionOnly ? "#fff" : c.ink, fontSize: 13 }}>Correct Page Number Only</Text>
            </Pressable>
          </View>
          <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
            <View style={{ flex: 1, minWidth: 110 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>CURRENT PAGE</Text>
              <TextInput value={manualPage} onChangeText={setManualPage} keyboardType="numeric" style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 7, padding: 9, color: c.ink }} />
            </View>
            <View style={{ flex: 1, minWidth: 110 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>TOTAL PAGES</Text>
              <TextInput value={manualTotal} onChangeText={setManualTotal} keyboardType="numeric" style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 7, padding: 9, color: c.ink }} />
            </View>
            <View style={{ flex: 1, minWidth: 130 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>CHAPTER</Text>
              <TextInput value={manualChapter} onChangeText={setManualChapter} style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 7, padding: 9, color: c.ink }} />
            </View>
          </View>
          {!isCorrectionOnly && (
            <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
              <View style={{ width: 120 }}>
                <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>MINUTES READ</Text>
                <TextInput value={manualMinutes} onChangeText={setManualMinutes} keyboardType="numeric" style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 7, padding: 9, color: c.ink }} />
              </View>
              <View style={{ flex: 1, minWidth: 140 }}>
                <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>DATE (YYYY-MM-DD)</Text>
                <TextInput value={manualDate} onChangeText={setManualDate} style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 7, padding: 9, color: c.ink }} />
              </View>
              <View style={{ flex: 2, minWidth: 180 }}>
                <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>SESSION NOTE</Text>
                <TextInput value={manualNote} onChangeText={setManualNote} placeholder="Optional reflection…" placeholderTextColor={c.meta} style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 7, padding: 9, color: c.ink }} />
              </View>
            </View>
          )}
          <Pressable
            disabled={savingManual}
            onPress={() => void submitManualProgress()}
            style={{ alignSelf: "flex-start", backgroundColor: c.accent, paddingHorizontal: 15, paddingVertical: 10, borderRadius: 9 }}
          >
            <Text style={{ color: "#fffaf1", fontWeight: "600" }}>
              {savingManual ? "Saving…" : isCorrectionOnly ? "Update Page Number" : "Save Reading Session"}
            </Text>
          </Pressable>
        </View>
      )}

      {/* Session History */}
      <View style={{ gap: 8 }}>
        <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>
          Recorded Sessions ({sessions.length})
        </Text>
        {loading && <ActivityIndicator color={c.brass} />}
        {!loading && !sessions.length && (
          <View style={cardStyle}>
            <Text style={{ color: c.meta, fontSize: 13 }}>
              No reading sessions logged yet. Start reading an ebook or log a physical reading session above.
            </Text>
          </View>
        )}
        {sessions.slice(0, 25).map((s) => (
          <View key={s.id} style={cardStyle}>
            <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center" }}>
              <Text style={{ fontFamily: "Title", fontSize: 18, color: c.ink }}>
                {s.book_title || "Book Session"} · {s.reading_format}
              </Text>
              <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
                {s.is_manual ? "MANUAL" : "AUTO"} · {s.session_status}
              </Text>
            </View>
            <Text style={{ fontFamily: "Body", fontSize: 13, color: c.body }}>
              {duration(s.active_seconds)} active · {s.pages_read} pages · {Math.round(Number(s.start_progress || 0))}% → {Math.round(Number(s.end_progress || 0))}%
              {s.end_chapter ? ` · ${s.end_chapter}` : ""}
            </Text>
            {!!s.note && <Text style={{ fontFamily: "Italic", fontSize: 13, color: c.meta }}>{s.note}</Text>}
            <Pressable
              onPress={() => {
                setEditingSession(s);
                setEditMinutes(String(Math.round(s.active_seconds / 60)));
                setEditPages(String(s.pages_read));
                setEditNote(s.note || "");
              }}
              style={{ alignSelf: "flex-start", backgroundColor: c.well, paddingHorizontal: 10, paddingVertical: 6, borderRadius: 6 }}
            >
              <Text style={{ color: c.ink, fontSize: 12 }}>Correct Session</Text>
            </Pressable>
          </View>
        ))}
      </View>

      <Modal visible={!!editingSession} transparent animationType="fade" onRequestClose={() => setEditingSession(null)}>
        <View style={{ flex: 1, backgroundColor: "#00000080", justifyContent: "center", padding: 18 }}>
          <View style={{ backgroundColor: c.paper, borderRadius: 12, padding: 18, maxWidth: 420, width: "100%", alignSelf: "center", gap: 10 }}>
            <Text style={{ fontFamily: "Title", fontSize: 20, color: c.ink }}>Correct Reading Session</Text>
            <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>ACTIVE MINUTES</Text>
            <TextInput value={editMinutes} onChangeText={setEditMinutes} keyboardType="numeric" style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 7, padding: 9, color: c.ink }} />
            <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>PAGES READ</Text>
            <TextInput value={editPages} onChangeText={setEditPages} keyboardType="numeric" style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 7, padding: 9, color: c.ink }} />
            <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>NOTE</Text>
            <TextInput value={editNote} onChangeText={setEditNote} style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 7, padding: 9, color: c.ink }} />
            <View style={{ flexDirection: "row", gap: 8 }}>
              <Pressable onPress={() => void saveSessionCorrection()} style={{ backgroundColor: c.accent, paddingHorizontal: 13, paddingVertical: 9, borderRadius: 8 }}>
                <Text style={{ color: "#fff" }}>Save Correction</Text>
              </Pressable>
              <Pressable onPress={() => setEditingSession(null)} style={{ backgroundColor: c.well, paddingHorizontal: 13, paddingVertical: 9, borderRadius: 8 }}>
                <Text style={{ color: c.ink }}>Cancel</Text>
              </Pressable>
            </View>
          </View>
        </View>
      </Modal>
    </View>
  );
}
