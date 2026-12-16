import React, { useMemo, useState } from "react";
import {
  BookOpen,
  Compass,
  FolderSearch,
  Headphones,
  Home,
  LayoutGrid,
  Library,
  Mic,
  NotebookPen,
  Settings,
  Sparkles,
  User,
  BarChart3,
  Bell,
} from "lucide-react";
import { ClayCard, SyncStatusPill, WaxSealBadge } from "./components/ClayUI";
import { ALL_71_SCREENS } from "./models/screens";
import { PhaseAScreens } from "./screens/PhaseAScreens";
import { PhaseBScreens } from "./screens/PhaseBScreens";
import { PhaseCScreens } from "./screens/PhaseCScreens";
import { PhaseDScreens } from "./screens/PhaseDScreens";
import { PhaseEScreens } from "./screens/PhaseEScreens";
import { PhaseFScreens } from "./screens/PhaseFScreens";
import { PhaseGScreens } from "./screens/PhaseGScreens";
import { PhaseHScreens } from "./screens/PhaseHScreens";
import { MandatoryScreens } from "./screens/MandatoryScreens";
import { BooklynnProvider, useBooklynn } from "./state/BooklynnContext";

const AppShell: React.FC = () => {
  const {
    state,
    currentScreen,
    syncState,
    online,
    audioPlayback,
    setAudioPlayback,
    dictationBanner,
    recentCinematicAchievement,
    dismissAchievementCinematic,
    toastMessage,
    navigate,
    syncNow,
  } = useBooklynn();

  const [showAllScreensModal, setShowAllScreensModal] = useState(false);
  const [screenSearch, setScreenSearch] = useState("");
  const isEntryScreen = currentScreen >= 1 && currentScreen <= 5;
  const unreadCount = state.notifications.filter((n) => !n.read).length;

  const filteredDirectory = useMemo(
    () =>
      ALL_71_SCREENS.filter((sc) => {
        if (!screenSearch.trim()) return true;
        const q = screenSearch.toLowerCase();
        return `${sc.number} ${sc.title} ${sc.phaseLabel} ${sc.description}`.toLowerCase().includes(q);
      }),
    [screenSearch]
  );

  const primaryTabs = [
    { screen: 6, label: "Home", Icon: Home },
    { screen: 7, label: "Library", Icon: Library },
    { screen: 9, label: "Discover", Icon: Compass },
    { screen: 16, label: "Shelves", Icon: LayoutGrid },
    { screen: 48, label: "Profile", Icon: User },
  ];

  const secondaryLinks = [
    { screen: 25, label: "Reading Hub", Icon: BookOpen },
    { screen: 30, label: "Audiobook Hub", Icon: Headphones },
    { screen: 28, label: "Journal & Reviews", Icon: NotebookPen },
    { screen: 66, label: "Voice Recorder", Icon: Mic },
    { screen: 67, label: "Transcriptions", Icon: Mic },
    { screen: 64, label: "Folder Scanner", Icon: FolderSearch },
    { screen: 40, label: "Statistics", Icon: BarChart3 },
    { screen: 61, label: "Booklynn AI", Icon: Sparkles },
    { screen: 59, label: `Notifications (${unreadCount})`, Icon: Bell },
    { screen: 51, label: "Settings", Icon: Settings },
  ];

  const renderActiveScreen = () => {
    if (currentScreen >= 1 && currentScreen <= 5) return <PhaseAScreens key={currentScreen} />;
    if (currentScreen >= 6 && currentScreen <= 15) return <PhaseBScreens key={currentScreen} />;
    if (currentScreen >= 16 && currentScreen <= 24) return <PhaseCScreens key={currentScreen} />;
    if (currentScreen >= 25 && currentScreen <= 29) return <PhaseDScreens key={currentScreen} />;
    if (currentScreen >= 30 && currentScreen <= 39) return <PhaseEScreens key={currentScreen} />;
    if (currentScreen >= 40 && currentScreen <= 47) return <PhaseFScreens key={currentScreen} />;
    if (currentScreen >= 48 && currentScreen <= 52) return <PhaseGScreens key={currentScreen} />;
    if (currentScreen >= 53 && currentScreen <= 63) return <PhaseHScreens key={currentScreen} />;
    return <MandatoryScreens key={currentScreen} />;
  };

  const activeAudioBook = audioPlayback ? state.books.find((b) => b.id === audioPlayback.bookId) : undefined;

  return (
    <div className="app-shell">
      {/* Adaptive Desktop Sidebar */}
      {!isEntryScreen && (
        <aside
          className="desktop-sidebar"
          style={{
            width: 268,
            flexShrink: 0,
            padding: "20px 16px",
            borderRight: "1px solid var(--border-clay)",
            background: "var(--bg-surface)",
            display: "flex",
            flexDirection: "column",
            gap: 14,
            position: "sticky",
            top: 0,
            height: "100vh",
            overflowY: "auto",
          }}
          aria-label="Primary Sanctuary Navigation"
        >
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
            <button
              type="button"
              onClick={() => navigate(6)}
              style={{ background: "none", border: "none", padding: 0, cursor: "pointer", textAlign: "left" }}
            >
              <div className="font-serif" style={{ fontSize: 26, fontWeight: 700, color: "var(--oxblood)" }}>
                Booklynn
              </div>
              <div className="font-italic-quote" style={{ fontSize: 12, color: "var(--text-meta)" }}>
                Warm Academia Sanctuary
              </div>
            </button>
          </div>

          <SyncStatusPill state={syncState} onClick={() => navigate(62)} />

          <div style={{ display: "grid", gap: 4 }}>
            <div className="font-mono-meta" style={{ fontSize: 10, color: "var(--text-meta)", padding: "4px 8px" }}>PRIMARY</div>
            {primaryTabs.map(({ screen, label, Icon }) => (
              <button
                key={screen}
                type="button"
                onClick={() => navigate(screen)}
                className={`clay-chip ${currentScreen === screen ? "active" : ""}`}
                style={{ justifyContent: "flex-start", borderRadius: 14, padding: "9px 12px" }}
              >
                <Icon size={16} />
                <span>{label}</span>
              </button>
            ))}
          </div>

          <div style={{ display: "grid", gap: 4 }}>
            <div className="font-mono-meta" style={{ fontSize: 10, color: "var(--text-meta)", padding: "4px 8px" }}>SANCTUARY STUDIOS</div>
            {secondaryLinks.map(({ screen, label, Icon }) => (
              <button
                key={screen}
                type="button"
                onClick={() => navigate(screen)}
                className={`clay-chip ${currentScreen === screen ? "active" : ""}`}
                style={{ justifyContent: "flex-start", borderRadius: 14, padding: "8px 12px", fontSize: 13 }}
              >
                <Icon size={15} />
                <span>{label}</span>
              </button>
            ))}
          </div>

          <button
            type="button"
            className="clay-btn clay-btn-brass"
            style={{ marginTop: "auto" }}
            onClick={() => setShowAllScreensModal(true)}
          >
            All 71 Screens Directory
          </button>
        </aside>
      )}

      {/* Main Content Area */}
      <main style={{ flex: 1, minWidth: 0, padding: "20px clamp(16px, 3vw, 34px) 120px" }}>
        {!online && (
          <div className="clay-recessed" style={{ padding: "10px 14px", marginBottom: 14, fontSize: 13, color: "var(--oxblood)" }}>
            You’re offline. Available books and saved content can still be accessed.
          </div>
        )}

        {/* Top compact bar on mobile or entry switcher */}
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 14, flexWrap: "wrap", gap: 8 }}>
          <div style={{ display: "flex", gap: 8, alignItems: "center" }}>
            {isEntryScreen && (
              <button type="button" className="clay-chip" onClick={() => setShowAllScreensModal(true)}>
                71 Screens Directory
              </button>
            )}
            {dictationBanner.active && (
              <button
                type="button"
                className="clay-chip active"
                onClick={() => navigate(66)}
                title="Return to active Voice Recorder"
              >
                <Mic size={14} /> {dictationBanner.paused ? "Paused" : "Listening…"} ({dictationBanner.elapsedSec}s)
              </button>
            )}
          </div>

          <div style={{ display: "flex", gap: 8, alignItems: "center" }}>
            {!isEntryScreen && (
              <button type="button" className="clay-chip" onClick={() => setShowAllScreensModal(true)}>
                Screens (1–71)
              </button>
            )}
            <SyncStatusPill state={syncState} onClick={syncNow} />
          </div>
        </div>

        <div style={{ maxWidth: 1120, margin: "0 auto" }}>{renderActiveScreen()}</div>
      </main>

      {/* Persistent Audiobook Mini-Player */}
      {!isEntryScreen && activeAudioBook && currentScreen !== 32 && (
        <div
          className="clay-card"
          style={{
            position: "fixed",
            right: 18,
            bottom: 84,
            zIndex: 40,
            padding: "10px 14px",
            display: "flex",
            alignItems: "center",
            gap: 12,
            maxWidth: 340,
          }}
        >
          <Headphones size={18} color="var(--oxblood)" />
          <button
            type="button"
            onClick={() => navigate(32, { bookId: activeAudioBook.id })}
            style={{ background: "none", border: "none", textAlign: "left", cursor: "pointer", padding: 0, color: "inherit", flex: 1 }}
          >
            <div style={{ fontWeight: 600, fontSize: 13 }}>{activeAudioBook.title}</div>
            <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--text-meta)" }}>
              {audioPlayback?.playing ? "Playing" : "Paused"} · {audioPlayback?.speed}×
            </div>
          </button>
          <button
            type="button"
            className="clay-chip active"
            style={{ minHeight: 32, padding: "4px 10px" }}
            onClick={() => setAudioPlayback((a) => (a ? { ...a, playing: !a.playing } : a))}
          >
            {audioPlayback?.playing ? "Pause" : "Play"}
          </button>
        </div>
      )}

      {/* Mobile Floating Matte Clay Navigation Dock */}
      {!isEntryScreen && (
        <nav
          className="mobile-dock-wrap"
          aria-label="Mobile Navigation Dock"
          style={{
            position: "fixed",
            bottom: 14,
            left: 12,
            right: 12,
            zIndex: 50,
            display: "flex",
            justifyContent: "center",
          }}
        >
          <div
            className="clay-dock"
            style={{
              display: "flex",
              gap: 4,
              padding: "6px 10px",
              width: "100%",
              maxWidth: 480,
              justifyContent: "space-around",
            }}
          >
            {primaryTabs.map(({ screen, label, Icon }) => {
              const active = currentScreen === screen;
              return (
                <button
                  key={screen}
                  type="button"
                  onClick={() => navigate(screen)}
                  style={{
                    background: active ? "var(--oxblood)" : "transparent",
                    color: active ? "#FBF8F3" : "var(--text-body)",
                    border: "none",
                    borderRadius: 999,
                    padding: "8px 12px",
                    minHeight: 44,
                    display: "flex",
                    flexDirection: "column",
                    alignItems: "center",
                    justifyContent: "center",
                    gap: 2,
                    fontSize: 11,
                    fontWeight: 600,
                    cursor: "pointer",
                  }}
                >
                  <Icon size={16} />
                  <span>{label}</span>
                </button>
              );
            })}
          </div>
        </nav>
      )}

      {/* Achievement Milestone Cinematic Overlay */}
      {recentCinematicAchievement && (
        <div
          role="dialog"
          aria-label="Achievement Unlocked"
          style={{
            position: "fixed",
            inset: 0,
            zIndex: 100,
            background: "rgba(24, 18, 15, 0.82)",
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            padding: 20,
          }}
        >
          <ClayCard feature style={{ maxWidth: 420, textAlign: "center", display: "grid", gap: 14, padding: 30 }}>
            <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--brass)" }}>MILESTONE UNLOCKED</div>
            <div style={{ display: "flex", justifyContent: "center" }}>
              <WaxSealBadge size={68} label="★" />
            </div>
            <h2 className="font-serif" style={{ margin: 0 }}>{recentCinematicAchievement.title}</h2>
            <p style={{ margin: 0, fontSize: 14 }}>{recentCinematicAchievement.description}</p>
            <button type="button" className="clay-btn clay-btn-primary" onClick={dismissAchievementCinematic}>
              Settle into Trophy Cabinet
            </button>
          </ClayCard>
        </div>
      )}

      {/* All 71 Screens Quick-Jump Modal */}
      {showAllScreensModal && (
        <div
          role="dialog"
          aria-label="All 71 Primary Screens Directory"
          style={{
            position: "fixed",
            inset: 0,
            zIndex: 90,
            background: "rgba(24, 18, 15, 0.72)",
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            padding: 16,
          }}
        >
          <ClayCard feature style={{ width: "100%", maxWidth: 920, maxHeight: "86vh", overflowY: "auto", display: "grid", gap: 14 }}>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 10 }}>
              <h2 className="font-serif" style={{ margin: 0 }}>All 71 Primary Screens · Phases A–H + Mandatory</h2>
              <button type="button" className="clay-btn" onClick={() => setShowAllScreensModal(false)}>Close</button>
            </div>
            <input
              className="clay-input"
              placeholder="Filter screens by number, title, or phase…"
              value={screenSearch}
              onChange={(e) => setScreenSearch(e.target.value)}
            />
            <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(230px, 1fr))", gap: 10 }}>
              {filteredDirectory.map((sc) => (
                <button
                  key={sc.number}
                  type="button"
                  onClick={() => {
                    navigate(sc.number);
                    setShowAllScreensModal(false);
                  }}
                  className="clay-recessed"
                  style={{
                    padding: 12,
                    textAlign: "left",
                    cursor: "pointer",
                    border: currentScreen === sc.number ? "2px solid var(--oxblood)" : "1px solid var(--border-clay)",
                    color: "inherit",
                  }}
                >
                  <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--brass)" }}>
                    #{sc.number} · {sc.phaseLabel}
                  </div>
                  <strong className="font-serif" style={{ fontSize: 16 }}>{sc.title}</strong>
                  <div style={{ fontSize: 12, color: "var(--text-meta)", marginTop: 2 }}>{sc.description}</div>
                </button>
              ))}
            </div>
          </ClayCard>
        </div>
      )}

      {/* Toast Feedback */}
      {toastMessage && (
        <div
          role="status"
          aria-live="polite"
          className="clay-card"
          style={{
            position: "fixed",
            top: 18,
            right: 18,
            zIndex: 110,
            padding: "10px 18px",
            background: "var(--oxblood)",
            color: "#FBF8F3",
            borderColor: "var(--brass)",
            fontWeight: 600,
            fontSize: 13,
          }}
        >
          {toastMessage}
        </div>
      )}
    </div>
  );
};

export function App() {
  return (
    <BooklynnProvider>
      <AppShell />
    </BooklynnProvider>
  );
}

export default App;
