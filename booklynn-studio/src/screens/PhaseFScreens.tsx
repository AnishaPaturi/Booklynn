import React, { useMemo, useState } from "react";
import { openPrintablePdfView } from "../adapters/exportAdapter";
import { ClayCard, SectionHeader, WaxSealBadge } from "../components/ClayUI";
import {
  computeAnalyticsSummary,
  computeBookshelfValuation,
  forecastBookCompletion,
} from "../core/analyticsEngine";
import { useBooklynn } from "../state/BooklynnContext";
import { SanctuaryCanvas3D } from "../three/SanctuaryCanvas3D";

export const PhaseFScreens: React.FC = () => {
  const { currentScreen, state, navigate, mutateState, dark, showToast } = useBooklynn();

  const activeBooks = useMemo(
    () => state.books.filter((b) => b.readingStatus !== "REMOVED" && !b.removedAt),
    [state.books]
  );

  const summary = useMemo(
    () => computeAnalyticsSummary(activeBooks, state.sessions, state.accountPrefs.annualBookGoal),
    [activeBooks, state.sessions, state.accountPrefs.annualBookGoal]
  );

  // Screen 40 — Statistics Dashboard
  if (currentScreen === 40) {
    const [range, setRange] = useState<"Today" | "This Week" | "This Month" | "This Year" | "All Time">("This Year");
    const kpis = [
      { label: "Books Completed", value: summary.booksCompleted, targetScreen: 22, color: "var(--oxblood)" },
      { label: "Pages Read", value: summary.pagesRead, targetScreen: 41, color: "var(--forest)" },
      { label: "Reading Time", value: `${summary.actualReadingMinutes}m`, targetScreen: 41, color: "var(--brass)" },
      { label: "Listening Time", value: `${summary.actualListeningMinutes}m`, targetScreen: 42, color: "var(--info)" },
      { label: "Chapters Heard", value: summary.chaptersHeard, targetScreen: 42, color: "var(--forest)" },
      { label: "Current Streak", value: `${summary.currentStreakDays}d`, targetScreen: 46, color: "var(--oxblood)" },
      { label: "Annual Goal", value: `${summary.booksCompleted}/${state.accountPrefs.annualBookGoal}`, targetScreen: 44, color: "var(--brass)" },
    ];

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Statistics Dashboard"
          subtitle="Unified reading, listening & literary milestones"
          screenNumber={40}
          right={
            <>
              <button type="button" className="clay-btn clay-btn-brass" onClick={() => navigate(47)}>Wrapped & Valuation</button>
              <button type="button" className="clay-btn" onClick={() => navigate(45)}>Achievements</button>
            </>
          }
        />

        <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
          {(["Today", "This Week", "This Month", "This Year", "All Time"] as const).map((r) => (
            <button key={r} type="button" className={`clay-chip ${range === r ? "active" : ""}`} onClick={() => setRange(r)}>
              {r}
            </button>
          ))}
        </div>

        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(170px, 1fr))", gap: 14 }}>
          {kpis.map((k) => (
            <ClayCard key={k.label}>
              <button
                type="button"
                onClick={() => navigate(k.targetScreen)}
                style={{ background: "none", border: "none", width: "100%", textAlign: "left", padding: 0, cursor: "pointer", color: "inherit" }}
              >
                <div className="font-mono-meta" style={{ fontSize: 30, fontWeight: 600, color: k.color }}>{k.value}</div>
                <div style={{ fontSize: 13, color: "var(--text-meta)", marginTop: 4 }}>{k.label}</div>
              </button>
            </ClayCard>
          ))}
        </div>

        <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
          <button type="button" className="clay-btn" onClick={() => navigate(41)}>Reading Analytics</button>
          <button type="button" className="clay-btn" onClick={() => navigate(42)}>Listening Analytics</button>
          <button type="button" className="clay-btn" onClick={() => navigate(43)}>Reading History</button>
          <button type="button" className="clay-btn" onClick={() => navigate(44)}>3D Goals & Plant</button>
          <button type="button" className="clay-btn" onClick={() => navigate(46)}>Calendar & Heatmap</button>
        </div>
      </div>
    );
  }

  // Screen 41 — Reading Analytics
  if (currentScreen === 41) {
    const readSessions = state.sessions.filter((s) => s.kind === "reading" || s.kind === "read_along");
    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader title="Reading Analytics" subtitle="Pace, format distribution & visual reading depth" screenNumber={41} />
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(210px, 1fr))", gap: 14 }}>
          <ClayCard><div className="font-mono-meta" style={{ fontSize: 28 }}>{summary.actualReadingMinutes} min</div><div>Visual Reading Time</div></ClayCard>
          <ClayCard><div className="font-mono-meta" style={{ fontSize: 28 }}>{summary.averageReadingPagesPerHour} p/hr</div><div>Average Reading Speed</div></ClayCard>
          <ClayCard><div className="font-mono-meta" style={{ fontSize: 28 }}>{readSessions.length}</div><div>Completed Sessions</div></ClayCard>
        </div>

        <ClayCard>
          <h3 className="font-serif" style={{ margin: "0 0 12px" }}>Format Distribution</h3>
          <div style={{ display: "grid", gap: 10 }}>
            {Object.entries(summary.formatDistribution).map(([fmt, count]) => {
              const pct = Math.round((count / Math.max(1, activeBooks.length)) * 100);
              return (
                <div key={fmt}>
                  <div style={{ display: "flex", justifyContent: "space-between", fontSize: 13, marginBottom: 4 }}>
                    <span>{fmt}</span>
                    <span className="font-mono-meta">{count} books ({pct}%)</span>
                  </div>
                  <div className="clay-recessed" style={{ height: 12, borderRadius: 999, overflow: "hidden" }}>
                    <div style={{ width: `${pct}%`, height: "100%", background: fmt === "Ebook" ? "var(--oxblood)" : fmt === "Audiobook" ? "var(--forest)" : "var(--brass)" }} />
                  </div>
                </div>
              );
            })}
          </div>
        </ClayCard>
      </div>
    );
  }

  // Screen 42 — Listening Analytics
  if (currentScreen === 42) {
    const listenSessions = state.sessions.filter((s) => s.kind !== "reading");
    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader title="Listening Analytics" subtitle="Actual listening time tracked distinctly from playback-speed content duration" screenNumber={42} />
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(210px, 1fr))", gap: 14 }}>
          <ClayCard><div className="font-mono-meta" style={{ fontSize: 28, color: "var(--forest)" }}>{summary.actualListeningMinutes} min</div><div>Actual Listening Time</div></ClayCard>
          <ClayCard><div className="font-mono-meta" style={{ fontSize: 28, color: "var(--brass)" }}>{summary.contentListeningMinutes} min</div><div>Content Duration Covered</div></ClayCard>
          <ClayCard><div className="font-mono-meta" style={{ fontSize: 28 }}>{summary.chaptersHeard}</div><div>Chapters Heard</div></ClayCard>
        </div>
        <ClayCard>
          <h3 className="font-serif" style={{ margin: "0 0 10px" }}>Playback Speed Breakdown ({listenSessions.length} sessions)</h3>
          {listenSessions.map((s) => (
            <div key={s.id} className="clay-recessed" style={{ padding: 10, marginBottom: 8, display: "flex", justifyContent: "space-between" }}>
              <span>{activeBooks.find((b) => b.id === s.bookId)?.title}</span>
              <span className="font-mono-meta" style={{ fontSize: 12 }}>{s.playbackSpeed}× · {Math.round(s.actualDurationSeconds / 60)}m real</span>
            </div>
          ))}
        </ClayCard>
      </div>
    );
  }

  // Screen 43 — Reading History
  if (currentScreen === 43) {
    const [typeFilter, setTypeFilter] = useState("ALL");
    const events = state.history.filter((e) => typeFilter === "ALL" || e.type === typeFilter);
    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader title="Reading History" subtitle="Chronological literary diary across reading cycles" screenNumber={43} />
        <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
          {["ALL", "SESSION_COMPLETED", "BOOK_COMPLETED", "REVIEW_CREATED", "BOOK_ABANDONED"].map((t) => (
            <button key={t} type="button" className={`clay-chip ${typeFilter === t ? "active" : ""}`} onClick={() => setTypeFilter(t)}>
              {t.replace("_", " ")}
            </button>
          ))}
        </div>
        {events.map((ev) => (
          <ClayCard key={ev.id} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 10 }}>
            <div>
              <strong>{ev.bookTitle || "Sanctuary"}</strong> · <span style={{ color: "var(--text-meta)" }}>{ev.type.replace("_", " ")}</span>
              <div style={{ fontSize: 13 }}>{ev.summary}</div>
            </div>
            <span className="font-mono-meta" style={{ fontSize: 12, color: "var(--text-meta)" }}>
              {new Date(ev.timestamp).toLocaleString()}
            </span>
          </ClayCard>
        ))}
      </div>
    );
  }

  // Screen 44 — Goals & Challenges (3D Goal Shelf + Plant Growth)
  if (currentScreen === 44) {
    const [newGoalLabel, setNewGoalLabel] = useState("");
    const [newGoalTarget, setNewGoalTarget] = useState("10");

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader title="Goals & Challenges" subtitle={`3D Annual Goal Shelf & Reading Plant (${summary.plantStage} stage)`} screenNumber={44} />
        <ClayCard feature>
          <SanctuaryCanvas3D
            mode="goal_shelf"
            books={activeBooks}
            sanctuary={state.sanctuary}
            dark={dark}
            height={270}
            onSelectBook={(id) => navigate(12, { bookId: id })}
          />
          <p style={{ margin: "10px 0 0", fontSize: 13, color: "var(--text-meta)" }}>
            Plant stage: <strong>{summary.plantStage}</strong> (Seedling → Growing → Flourishing → Blooming). Missing a reading day never kills your plant.
          </p>
        </ClayCard>

        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(240px, 1fr))", gap: 14 }}>
          {state.goals.map((g) => {
            const pct = Math.min(100, Math.round((g.current / Math.max(1, g.target)) * 100));
            return (
              <ClayCard key={g.id}>
                <div style={{ fontWeight: 600 }}>{g.label}</div>
                <div className="font-mono-meta" style={{ fontSize: 22, color: "var(--oxblood)", margin: "6px 0" }}>
                  {g.current} / {g.target} {g.unit}
                </div>
                <div className="clay-recessed" style={{ height: 10, borderRadius: 999, overflow: "hidden" }}>
                  <div style={{ width: `${pct}%`, height: "100%", background: "var(--forest)" }} />
                </div>
              </ClayCard>
            );
          })}
        </div>

        <ClayCard style={{ display: "flex", gap: 10, flexWrap: "wrap", alignItems: "center" }}>
          <input className="clay-input" style={{ flex: 1, minWidth: 200 }} placeholder="New custom challenge title" value={newGoalLabel} onChange={(e) => setNewGoalLabel(e.target.value)} />
          <input className="clay-input" style={{ width: 100 }} type="number" min={1} value={newGoalTarget} onChange={(e) => setNewGoalTarget(e.target.value)} />
          <button
            type="button"
            className="clay-btn clay-btn-primary"
            onClick={() => {
              if (!newGoalLabel.trim()) return;
              mutateState((p) => ({
                ...p,
                goals: [
                  ...p.goals,
                  { id: `goal-${Date.now()}`, kind: "custom", label: newGoalLabel.trim(), target: Math.max(1, Number(newGoalTarget || 1)), current: 0, unit: "books", year: 2026 },
                ],
              }));
              setNewGoalLabel("");
              showToast("Created custom reading challenge.");
            }}
          >
            Add Challenge
          </button>
        </ClayCard>
      </div>
    );
  }

  // Screen 45 — Achievements & 3D Trophy Cabinet
  if (currentScreen === 45) {
    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader title="Achievements & 3D Trophy Cabinet" subtitle="Medallions, wax seals & milestone cinematics earned from real records" screenNumber={45} />
        <ClayCard feature>
          <SanctuaryCanvas3D mode="trophy_cabinet" books={activeBooks} dark={dark} height={280} />
        </ClayCard>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(240px, 1fr))", gap: 12 }}>
          {state.achievements.map((a) => (
            <ClayCard key={a.id} style={{ opacity: a.unlocked ? 1 : 0.72 }}>
              <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                <strong className="font-serif" style={{ fontSize: 18 }}>{a.title}</strong>
                {a.unlocked ? <WaxSealBadge size={28} /> : <span className="font-mono-meta" style={{ fontSize: 11 }}>{a.progress}/{a.target}</span>}
              </div>
              <p style={{ fontSize: 13, color: "var(--text-meta)", margin: "6px 0 0" }}>{a.description}</p>
            </ClayCard>
          ))}
        </div>
      </div>
    );
  }

  // Screen 46 — Calendar & Streaks
  if (currentScreen === 46) {
    const [selectedDay, setSelectedDay] = useState("2026-12-15");
    const [modeFilter, setModeFilter] = useState<"combined" | "reading" | "listening">("combined");
    const days = Array.from({ length: 31 }, (_, i) => `2026-12-${String(i + 1).padStart(2, "0")}`);
    const daySessions = state.sessions.filter(
      (s) => s.startedAt.startsWith(selectedDay) && (modeFilter === "combined" || s.kind === modeFilter)
    );

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader title="Calendar & Streaks" subtitle={`Current streak: ${summary.currentStreakDays}d · Longest: ${summary.longestStreakDays}d`} screenNumber={46} />
        <div style={{ display: "flex", gap: 8 }}>
          {(["combined", "reading", "listening"] as const).map((f) => (
            <button key={f} type="button" className={`clay-chip ${modeFilter === f ? "active" : ""}`} onClick={() => setModeFilter(f)}>
              {f}
            </button>
          ))}
        </div>
        <ClayCard>
          <div style={{ fontWeight: 600, marginBottom: 10 }}>December 2026</div>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(7, minmax(0, 1fr))", gap: 6 }}>
            {days.map((d) => {
              const count = state.sessions.filter((s) => s.startedAt.startsWith(d)).length;
              return (
                <button
                  key={d}
                  type="button"
                  onClick={() => setSelectedDay(d)}
                  className="clay-recessed"
                  style={{
                    padding: "10px 4px",
                    textAlign: "center",
                    cursor: "pointer",
                    border: selectedDay === d ? "2px solid var(--oxblood)" : "1px solid var(--border-clay)",
                    background: count > 0 ? "rgba(56,79,62,0.22)" : undefined,
                  }}
                >
                  <div className="font-mono-meta" style={{ fontSize: 12 }}>{d.slice(-2)}</div>
                  <div style={{ fontSize: 10, color: count > 0 ? "var(--forest)" : "var(--text-meta)" }}>
                    {count > 0 ? `${count} sess` : "—"}
                  </div>
                </button>
              );
            })}
          </div>
        </ClayCard>

        <ClayCard>
          <h3 className="font-serif" style={{ margin: "0 0 8px" }}>Activity on {selectedDay}</h3>
          {daySessions.length === 0 ? (
            <p style={{ margin: 0, color: "var(--text-meta)" }}>No logged sessions on this date.</p>
          ) : (
            daySessions.map((s) => (
              <div key={s.id} className="clay-recessed" style={{ padding: 10, marginBottom: 6 }}>
                <strong>{activeBooks.find((b) => b.id === s.bookId)?.title}</strong> · {s.kind} · {Math.round(s.actualDurationSeconds / 60)} min
              </div>
            ))
          )}
        </ClayCard>
      </div>
    );
  }

  // Screen 47 — Reading Wrapped, Library Insights, Valuation, 3D Museum, Time Capsule & Forecast
  const valuation = useMemo(() => computeBookshelfValuation(activeBooks), [activeBooks]);
  const [subTab, setSubTab] = useState<"wrapped" | "valuation" | "museum" | "capsule" | "forecast">("wrapped");
  const uniqueAuthors = new Set(activeBooks.map((b) => b.author)).size;

  return (
    <div style={{ display: "grid", gap: 18 }}>
      <SectionHeader title="Reading Wrapped & Library Insights" subtitle="Story cards, private valuation, 3D museum, time capsule & forecasts" screenNumber={47} />
      <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
        {[
          { id: "wrapped", label: "Wrapped & Personality" },
          { id: "valuation", label: "Bookshelf Valuation" },
          { id: "museum", label: "3D Reading Museum" },
          { id: "capsule", label: "Time Capsule" },
          { id: "forecast", label: "Reading Forecast" },
        ].map((t) => (
          <button key={t.id} type="button" className={`clay-chip ${subTab === t.id ? "active" : ""}`} onClick={() => setSubTab(t.id as typeof subTab)}>
            {t.label}
          </button>
        ))}
      </div>

      {subTab === "wrapped" && (
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(260px, 1fr))", gap: 16 }}>
          <ClayCard feature>
            <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--brass)" }}>PLAYFUL LITERARY PERSONALITY</div>
            <h2 className="font-serif" style={{ margin: "6px 0" }}>{summary.readingPersonality.title}</h2>
            <p className="font-italic-quote" style={{ margin: "0 0 8px" }}>{summary.readingPersonality.subtitle}</p>
            <div style={{ fontSize: 12, color: "var(--text-meta)" }}>{summary.readingPersonality.basis}</div>
          </ClayCard>
          <ClayCard>
            <h3 className="font-serif" style={{ margin: "0 0 8px" }}>Library Insights</h3>
            <ul style={{ margin: 0, paddingLeft: 18, fontSize: 14 }}>
              <li>Total books: {activeBooks.length}</li>
              <li>Unique authors: {uniqueAuthors}</li>
              <li>Completed: {summary.booksCompleted}</li>
              <li>Highlights saved: {state.highlights.length}</li>
            </ul>
          </ClayCard>
        </div>
      )}

      {subTab === "valuation" && (
        <ClayCard feature style={{ display: "grid", gap: 10 }}>
          <h3 className="font-serif" style={{ margin: 0 }}>Bookshelf Valuation (Private by Default)</h3>
          <p style={{ margin: 0, fontSize: 13, color: "var(--text-meta)" }}>
            Deduplicated across shelves. Books without recorded prices ({valuation.booksUnknownPrice}) are counted as unknown—never $0.
          </p>
          {Object.entries(valuation.totalsByCurrency).map(([cur, tot]) => (
            <div key={cur} className="clay-recessed" style={{ padding: 14, display: "flex", justifyContent: "space-between", flexWrap: "wrap" }}>
              <div>Recorded Purchase ({cur}): <strong>${tot.purchaseTotal.toFixed(2)}</strong></div>
              <div>Estimated Replacement ({cur}): <strong>${tot.replacementTotal.toFixed(2)}</strong></div>
            </div>
          ))}
        </ClayCard>
      )}

      {subTab === "museum" && (
        <ClayCard feature>
          <SanctuaryCanvas3D mode="trophy_cabinet" books={activeBooks} dark={dark} height={320} />
          <p style={{ margin: "10px 0 0", fontSize: 13, color: "var(--text-meta)" }}>
            Explore your completed volumes, medallions, and milestone keepsakes in 3D.
          </p>
        </ClayCard>
      )}

      {subTab === "capsule" && (
        <ClayCard feature style={{ display: "grid", gap: 10 }}>
          <h3 className="font-serif" style={{ margin: 0 }}>2026 Reading Time Capsule</h3>
          <p style={{ margin: 0 }}>
            Preserves {summary.booksCompleted} completed books, {state.highlights.length} quotes, {state.reviews.length} illustrated review(s), and {state.transcriptions.length} voice reflection(s).
          </p>
          <button
            type="button"
            className="clay-btn clay-btn-primary"
            style={{ width: "fit-content" }}
            onClick={() =>
              openPrintablePdfView(
                "2026 Booklynn Reading Time Capsule",
                `<h1>${state.user.displayName}’s 2026 Reading Time Capsule</h1><p>${summary.booksCompleted} books completed · ${summary.pagesRead} pages read</p><blockquote>${state.highlights[0]?.quoteText || ""}</blockquote>`
              )
            }
          >
            Export Time Capsule PDF
          </button>
        </ClayCard>
      )}

      {subTab === "forecast" && (
        <ClayCard style={{ display: "grid", gap: 10 }}>
          <h3 className="font-serif" style={{ margin: 0 }}>Estimated Completion Dates</h3>
          {activeBooks.filter((b) => b.readingStatus !== "COMPLETED").map((b) => (
            <div key={b.id} className="clay-recessed" style={{ padding: 10, display: "flex", justifyContent: "space-between", flexWrap: "wrap" }}>
              <strong>{b.title}</strong>
              <span className="font-mono-meta" style={{ fontSize: 12 }}>{forecastBookCompletion(b)}</span>
            </div>
          ))}
        </ClayCard>
      )}
    </div>
  );
};
