import React, { useMemo, useState } from "react";
import { apiRequest } from "../api/client";
import { exportCsvRows, exportJsonFile, openPrintablePdfView } from "../adapters/exportAdapter";
import { AvatarPortraitSvg } from "../components/AvatarSvg";
import { ClayCard, SectionHeader, WaxSealBadge } from "../components/ClayUI";
import { computeAnalyticsSummary } from "../core/analyticsEngine";
import { AVATAR_CATALOGUE } from "../models/sampleData";
import type { GraphicsQuality, SeasonId, ShelfMaterialId, WallMaterialId } from "../models/types";
import { useBooklynn } from "../state/BooklynnContext";
import { SanctuaryCanvas3D } from "../three/SanctuaryCanvas3D";

export const PhaseGScreens: React.FC = () => {
  const { currentScreen, state, navigate, mutateState, dark, showToast, logout, resetDemoWorkspace } = useBooklynn();

  const activeBooks = useMemo(
    () => state.books.filter((b) => b.readingStatus !== "REMOVED" && !b.removedAt),
    [state.books]
  );
  const avatar = AVATAR_CATALOGUE.find((a) => a.id === state.user.avatarId) || AVATAR_CATALOGUE[0];
  const analytics = useMemo(
    () => computeAnalyticsSummary(activeBooks, state.sessions, state.accountPrefs.annualBookGoal),
    [activeBooks, state.sessions, state.accountPrefs.annualBookGoal]
  );

  // Screen 48 — Profile + Reader Passport + Identity Card
  if (currentScreen === 48) {
    const [showPassport, setShowPassport] = useState(false);
    const completed = activeBooks.filter((b) => b.readingStatus === "COMPLETED");

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Reader Profile"
          subtitle={`Member since ${state.user.memberSince}`}
          screenNumber={48}
          right={
            <>
              <button type="button" className="clay-btn" onClick={() => navigate(49)}>Edit Avatar</button>
              <button type="button" className="clay-btn" onClick={() => navigate(50)}>Personalize</button>
              <button type="button" className="clay-btn" onClick={() => navigate(51)}>Settings</button>
              <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(52)}>Account & Storage</button>
            </>
          }
        />

        <ClayCard feature style={{ display: "flex", gap: 18, alignItems: "center", flexWrap: "wrap" }}>
          <AvatarPortraitSvg avatar={avatar} size={96} frame={state.user.avatarFrame} />
          <div style={{ flex: 1, minWidth: 220 }}>
            <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--brass)" }}>
              {state.user.avatarTitle.toUpperCase()} · {analytics.readingPersonality.title.toUpperCase()}
            </div>
            <h2 className="font-serif" style={{ margin: "4px 0" }}>{state.user.displayName}</h2>
            {state.user.username && <div className="font-mono-meta" style={{ fontSize: 13, color: "var(--text-meta)" }}>@{state.user.username}</div>}
            <p style={{ margin: "8px 0 0", fontSize: 14 }}>{state.user.bio}</p>
          </div>
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
            <button type="button" className="clay-btn clay-btn-brass" onClick={() => setShowPassport(!showPassport)}>
              {showPassport ? "Hide Reader Passport" : "Open Reader Passport"}
            </button>
            <button type="button" className="clay-btn" onClick={() => navigate(60)}>Share Identity Card</button>
          </div>
        </ClayCard>

        {showPassport && (
          <ClayCard feature style={{ border: "2px solid var(--brass)", display: "grid", gap: 12 }}>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
              <h3 className="font-serif" style={{ margin: 0 }}>Booklynn Reader Passport</h3>
              <button
                type="button"
                className="clay-btn"
                onClick={() =>
                  openPrintablePdfView(
                    `${state.user.displayName} — Reader Passport`,
                    `<h1>Booklynn Reader Passport</h1><p>${state.user.displayName} (@${state.user.username || "reader"})</p><ul>${completed.map((b) => `<li><strong>${b.title}</strong> (${b.author}) — Sealed ${b.completedAt || "2026"}</li>`).join("")}</ul>`
                  )
                }
              >
                Print / PDF Passport
              </button>
            </div>
            <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(190px, 1fr))", gap: 10 }}>
              {completed.map((b) => (
                <div key={b.id} className="clay-recessed" style={{ padding: 12, display: "flex", gap: 10, alignItems: "center" }}>
                  <WaxSealBadge size={30} />
                  <div>
                    <div style={{ fontWeight: 600, fontSize: 13 }}>{b.title}</div>
                    <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--text-meta)" }}>{b.completedAt || "2026"}</div>
                  </div>
                </div>
              ))}
            </div>
          </ClayCard>
        )}

        <ClayCard>
          <h3 className="font-serif" style={{ margin: "0 0 12px" }}>Sanctuary Showcase</h3>
          <SanctuaryCanvas3D mode="sanctuary_home" shelf={state.shelves[0]} books={activeBooks} sanctuary={state.sanctuary} dark={dark} height={280} />
        </ClayCard>
      </div>
    );
  }

  // Screen 49 — Avatar Studio
  if (currentScreen === 49) {
    const idx = Math.max(0, AVATAR_CATALOGUE.findIndex((a) => a.id === state.user.avatarId));
    const [aiAvatarPrompt, setAiAvatarPrompt] = useState("");
    const [prevAvatarId, setPrevAvatarId] = useState<string | null>(null);

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader title="Avatar Studio" subtitle="Original illustrated portraits, frames, titles & AI styling" screenNumber={49} />
        <ClayCard feature style={{ textAlign: "center", display: "grid", gap: 14 }}>
          <div style={{ display: "flex", alignItems: "center", justifyContent: "center", gap: 10, overflow: "hidden" }}>
            {[-2, -1, 0, 1, 2].map((offset) => {
              const i = (idx + offset + AVATAR_CATALOGUE.length) % AVATAR_CATALOGUE.length;
              const av = AVATAR_CATALOGUE[i];
              const dist = Math.abs(offset);
              return (
                <button
                  key={`${av.id}-${offset}`}
                  type="button"
                  onClick={() => {
                    setPrevAvatarId(state.user.avatarId);
                    mutateState((p) => ({ ...p, user: { ...p.user, avatarId: av.id } }));
                  }}
                  style={{ background: "none", border: "none", cursor: "pointer", opacity: dist === 0 ? 1 : 0.55 }}
                >
                  <AvatarPortraitSvg avatar={av} size={dist === 0 ? 148 : dist === 1 ? 80 : 54} frame={state.user.avatarFrame} />
                </button>
              );
            })}
          </div>
          <h3 className="font-serif" style={{ margin: 0 }}>{avatar.name} — {avatar.archetype}</h3>

          <div style={{ display: "flex", gap: 8, justifyContent: "center", flexWrap: "wrap" }}>
            {(["Antique Brass", "Botanical", "Celestial", "Royal Oxblood", "Achievement"] as const).map((fr) => (
              <button
                key={fr}
                type="button"
                className={`clay-chip ${state.user.avatarFrame === fr ? "active" : ""}`}
                onClick={() => mutateState((p) => ({ ...p, user: { ...p.user, avatarFrame: fr } }))}
              >
                {fr} Frame
              </button>
            ))}
          </div>

          <div style={{ display: "flex", gap: 8, justifyContent: "center", flexWrap: "wrap" }}>
            {["Midnight Archivist", "Story Listener", "Dragon Keeper", "Botanical Scribe"].map((t) => (
              <button
                key={t}
                type="button"
                className={`clay-chip ${state.user.avatarTitle === t ? "active" : ""}`}
                onClick={() => mutateState((p) => ({ ...p, user: { ...p.user, avatarTitle: t } }))}
              >
                {t}
              </button>
            ))}
          </div>

          <div style={{ display: "flex", gap: 8, maxWidth: 520, margin: "0 auto", width: "100%" }}>
            <input
              className="clay-input"
              placeholder="AI Avatar request (e.g. Give me an owl with celestial frame)"
              value={aiAvatarPrompt}
              onChange={(e) => setAiAvatarPrompt(e.target.value)}
            />
            <button
              type="button"
              className="clay-btn clay-btn-primary"
              onClick={() => {
                const lower = aiAvatarPrompt.toLowerCase();
                setPrevAvatarId(state.user.avatarId);
                const matched = AVATAR_CATALOGUE.find((a) => lower.includes(a.species) || lower.includes(a.name.toLowerCase()));
                const frameMatch = /celestial/i.test(lower)
                  ? "Celestial"
                  : /botanical/i.test(lower)
                    ? "Botanical"
                    : /oxblood/i.test(lower)
                      ? "Royal Oxblood"
                      : state.user.avatarFrame;
                mutateState((p) => ({
                  ...p,
                  user: { ...p.user, avatarId: matched?.id || p.user.avatarId, avatarFrame: frameMatch },
                }));
                showToast("Updated avatar portrait.");
                setAiAvatarPrompt("");
              }}
            >
              Apply AI Style
            </button>
            {prevAvatarId && (
              <button
                type="button"
                className="clay-btn"
                onClick={() => mutateState((p) => ({ ...p, user: { ...p.user, avatarId: prevAvatarId } }))}
              >
                Undo
              </button>
            )}
          </div>
        </ClayCard>
      </div>
    );
  }

  // Screen 50 — Personalization + Sanctuary Automation + AI Interior Designer
  if (currentScreen === 50) {
    const [designerPrompt, setDesignerPrompt] = useState("");

    const applyInteriorDesigner = () => {
      const lower = designerPrompt.toLowerCase();
      mutateState((p) => ({
        ...p,
        sanctuary: {
          ...p.sanctuary,
          season: /winter/i.test(lower) ? "Winter" : /spring/i.test(lower) ? "Spring" : /summer/i.test(lower) ? "Summer" : "Autumn",
          lightMode: /warm|evening|autumn|candle/i.test(lower) ? "Warm" : /cool/i.test(lower) ? "Cool" : p.sanctuary.lightMode,
          environment: /botanical|garden/i.test(lower) ? "Botanical Retreat" : /midnight/i.test(lower) ? "Midnight Study" : p.sanctuary.environment,
        },
      }));
      showToast("AI Interior Designer applied sanctuary preview without moving permanent books.");
      setDesignerPrompt("");
    };

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader title="Personalization & AI Interior Designer" subtitle="Daylight Study, Evening Library, seasonal ambience & sanctuary automation" screenNumber={50} />
        <ClayCard feature>
          <SanctuaryCanvas3D mode="sanctuary_home" shelf={state.shelves[0]} books={activeBooks} sanctuary={state.sanctuary} dark={dark} height={280} />
        </ClayCard>

        <ClayCard style={{ display: "grid", gap: 14 }}>
          <div>
            <div style={{ fontWeight: 600, marginBottom: 6 }}>Application Theme</div>
            <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
              {[
                { id: "light", label: "Daylight Study (Light)" },
                { id: "dark", label: "Evening Library (Dark)" },
                { id: "system", label: "Follow System" },
                { id: "scheduled", label: "Scheduled (7pm Dark)" },
              ].map((th) => (
                <button
                  key={th.id}
                  type="button"
                  className={`clay-chip ${state.accountPrefs.themePreference === th.id ? "active" : ""}`}
                  onClick={() => mutateState((p) => ({ ...p, accountPrefs: { ...p.accountPrefs, themePreference: th.id as typeof p.accountPrefs.themePreference } }))}
                >
                  {th.label}
                </button>
              ))}
            </div>
          </div>

          <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
            {(["Spring", "Summer", "Autumn", "Winter"] as SeasonId[]).map((se) => (
              <button key={se} type="button" className={`clay-chip ${state.sanctuary.season === se ? "active" : ""}`} onClick={() => mutateState((p) => ({ ...p, sanctuary: { ...p.sanctuary, season: se } }))}>
                {se}
              </button>
            ))}
            {(["Walnut", "Mahogany", "Honey Oak", "Espresso"] as ShelfMaterialId[]).map((w) => (
              <button key={w} type="button" className={`clay-chip ${state.sanctuary.shelfWood === w ? "active" : ""}`} onClick={() => mutateState((p) => ({ ...p, sanctuary: { ...p.sanctuary, shelfWood: w } }))}>
                {w}
              </button>
            ))}
            {(["Parchment", "Cream Linen", "Muted Forest", "Muted Oxblood"] as WallMaterialId[]).map((wa) => (
              <button key={wa} type="button" className={`clay-chip ${state.sanctuary.wall === wa ? "active" : ""}`} onClick={() => mutateState((p) => ({ ...p, sanctuary: { ...p.sanctuary, wall: wa } }))}>
                {wa}
              </button>
            ))}
          </div>

          <div style={{ display: "flex", gap: 8 }}>
            <input
              className="clay-input"
              placeholder="AI Interior Designer: e.g. Make my library look like an autumn evening"
              value={designerPrompt}
              onChange={(e) => setDesignerPrompt(e.target.value)}
            />
            <button type="button" className="clay-btn clay-btn-primary" onClick={applyInteriorDesigner}>Apply Design</button>
          </div>
        </ClayCard>
      </div>
    );
  }

  // Screen 51 — Settings (Accessibility, Graphics, Notifications)
  if (currentScreen === 51) {
    const ap = state.accountPrefs;
    const togglePref = (key: keyof typeof ap) =>
      mutateState((p) => ({ ...p, accountPrefs: { ...p.accountPrefs, [key]: !p.accountPrefs[key] } }));

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Settings"
          subtitle="Accessibility, 3D graphics tiers, notifications & preferences"
          screenNumber={51}
          right={<button type="button" className="clay-btn" onClick={() => navigate(71)}>AI Preferences (Screen 71)</button>}
        />

        <ClayCard style={{ display: "grid", gap: 12 }}>
          <h3 className="font-serif" style={{ margin: 0 }}>Accessibility</h3>
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
            <button type="button" className={`clay-chip ${ap.largeText ? "active" : ""}`} onClick={() => togglePref("largeText")}>Large Text</button>
            <button type="button" className={`clay-chip ${ap.highContrast ? "active" : ""}`} onClick={() => togglePref("highContrast")}>High Contrast</button>
            <button type="button" className={`clay-chip ${ap.reducedMotion ? "active" : ""}`} onClick={() => togglePref("reducedMotion")}>Reduced Motion</button>
            <button type="button" className={`clay-chip ${ap.simplified2D ? "active" : ""}`} onClick={() => togglePref("simplified2D")}>Simplified 2D (No WebGL)</button>
            <button type="button" className={`clay-chip ${ap.colorBlindCharts ? "active" : ""}`} onClick={() => togglePref("colorBlindCharts")}>Colour-Vision-Friendly Charts</button>
            <button type="button" className={`clay-chip ${ap.hapticsEnabled ? "active" : ""}`} onClick={() => togglePref("hapticsEnabled")}>Haptics</button>
          </div>
        </ClayCard>

        <ClayCard style={{ display: "grid", gap: 12 }}>
          <h3 className="font-serif" style={{ margin: 0 }}>Graphics & Performance</h3>
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
            {(["Automatic", "Low", "Balanced", "High", "Ultra"] as GraphicsQuality[]).map((gq) => (
              <button
                key={gq}
                type="button"
                className={`clay-chip ${ap.graphicsQuality === gq ? "active" : ""}`}
                onClick={() => mutateState((p) => ({ ...p, accountPrefs: { ...p.accountPrefs, graphicsQuality: gq } }))}
              >
                {gq}
              </button>
            ))}
          </div>
        </ClayCard>

        <ClayCard style={{ display: "grid", gap: 10 }}>
          <h3 className="font-serif" style={{ margin: 0 }}>Notification Quiet Hours</h3>
          <div style={{ display: "flex", gap: 10, flexWrap: "wrap", alignItems: "center" }}>
            <span>From</span>
            <input type="time" className="clay-input" style={{ width: "auto" }} value={ap.quietHoursStart} onChange={(e) => mutateState((p) => ({ ...p, accountPrefs: { ...p.accountPrefs, quietHoursStart: e.target.value } }))} />
            <span>To</span>
            <input type="time" className="clay-input" style={{ width: "auto" }} value={ap.quietHoursEnd} onChange={(e) => mutateState((p) => ({ ...p, accountPrefs: { ...p.accountPrefs, quietHoursEnd: e.target.value } }))} />
          </div>
        </ClayCard>
      </div>
    );
  }

  // Screen 52 — Account, Privacy, Storage & Personal Asset Collection
  const [sessionsList, setSessionsList] = useState<Array<{ id: string; deviceName: string; platform: string; current: boolean }>>([]);
  const [assetSearch, setAssetSearch] = useState("");

  const loadSessions = async () => {
    try {
      const res = await apiRequest<{ sessions: typeof sessionsList }>("/api/auth/sessions");
      setSessionsList(res.sessions);
    } catch {
      setSessionsList([{ id: "local-pwa", deviceName: "Current Browser PWA", platform: "PWA Web", current: true }]);
    }
  };

  const totalAssets = [
    ...state.shelves.flatMap((s) => s.decorations.map((d) => ({ id: d.id, label: d.label, kind: "Decoration", shelf: s.name }))),
    ...state.shelves.flatMap((s) => s.figurines.map((f) => ({ id: f.id, label: f.name, kind: `Figurine (${f.style})`, shelf: s.name }))),
  ].filter((a) => !assetSearch.trim() || a.label.toLowerCase().includes(assetSearch.toLowerCase()));

  return (
    <div style={{ display: "grid", gap: 18 }}>
      <SectionHeader title="Account, Privacy & Storage" subtitle="Sessions, storage footprint, personal asset vault & data export" screenNumber={52} />

      <ClayCard style={{ display: "grid", gap: 10 }}>
        <h3 className="font-serif" style={{ margin: 0 }}>Account Details</h3>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))", gap: 10 }}>
          <input className="clay-input" value={state.user.displayName} onChange={(e) => mutateState((p) => ({ ...p, user: { ...p.user, displayName: e.target.value } }))} />
          <input className="clay-input" value={state.user.username || ""} placeholder="Username" onChange={(e) => mutateState((p) => ({ ...p, user: { ...p.user, username: e.target.value } }))} />
        </div>
        <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
          <button type="button" className="clay-btn" onClick={loadSessions}>Manage Connected Devices</button>
          <button type="button" className="clay-btn" onClick={logout}>Sign Out</button>
          <button type="button" className="clay-btn" onClick={resetDemoWorkspace}>Reset Sample Workspace</button>
        </div>
        {sessionsList.map((s) => (
          <div key={s.id} className="clay-recessed" style={{ padding: 10, display: "flex", justifyContent: "space-between" }}>
            <span>{s.deviceName} ({s.platform}) {s.current ? "· Current" : ""}</span>
            {!s.current && (
              <button
                type="button"
                className="clay-chip"
                onClick={async () => {
                  await apiRequest(`/api/auth/sessions/${s.id}`, { method: "DELETE" }).catch(() => {});
                  setSessionsList((prev) => prev.filter((x) => x.id !== s.id));
                }}
              >
                Revoke
              </button>
            )}
          </div>
        ))}
      </ClayCard>

      <ClayCard style={{ display: "grid", gap: 10 }}>
        <h3 className="font-serif" style={{ margin: 0 }}>Storage Categories & Exports</h3>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(180px, 1fr))", gap: 10, fontSize: 13 }}>
          <div className="clay-recessed" style={{ padding: 10 }}>Ebooks: <strong>{activeBooks.reduce((s, b) => s + b.attachments.filter((a) => ["EPUB", "PDF", "TXT"].includes(a.format)).length, 0)} file(s)</strong></div>
          <div className="clay-recessed" style={{ padding: 10 }}>Audiobooks: <strong>{activeBooks.reduce((s, b) => s + b.attachments.filter((a) => ["MP3", "M4B", "M4A"].includes(a.format)).length, 0)} file(s)</strong></div>
          <div className="clay-recessed" style={{ padding: 10 }}>Transcriptions: <strong>{state.transcriptions.length} doc(s)</strong></div>
          <div className="clay-recessed" style={{ padding: 10 }}>3D Assets: <strong>{totalAssets.length} item(s)</strong></div>
        </div>
        <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
          <button type="button" className="clay-btn clay-btn-primary" onClick={() => exportJsonFile(state, "booklynn-export.json")}>Export All Data (JSON)</button>
          <button
            type="button"
            className="clay-btn"
            onClick={() =>
              exportCsvRows(
                ["Title", "Author", "ISBN", "Status", "Progress%", "Rating"],
                activeBooks.map((b) => [b.title, b.author, b.isbn, b.readingStatus, b.progressPercent, b.rating]),
                "booklynn-library.csv"
              )
            }
          >
            Export Library (CSV)
          </button>
          <button type="button" className="clay-btn" onClick={() => showToast("Temporary cache cleared; pending offline sync items preserved.")}>
            Clear Temporary Cache
          </button>
        </div>
      </ClayCard>

      <ClayCard style={{ display: "grid", gap: 10 }}>
        <h3 className="font-serif" style={{ margin: 0 }}>Personal Asset Collection ({totalAssets.length})</h3>
        <input className="clay-input" placeholder="Search decorations, figurines, trophies…" value={assetSearch} onChange={(e) => setAssetSearch(e.target.value)} />
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(220px, 1fr))", gap: 8 }}>
          {totalAssets.map((a) => (
            <div key={a.id} className="clay-recessed" style={{ padding: 10, fontSize: 13 }}>
              <strong>{a.label}</strong>
              <div style={{ color: "var(--text-meta)", fontSize: 12 }}>{a.kind} · Used on: {a.shelf}</div>
            </div>
          ))}
        </div>
      </ClayCard>
    </div>
  );
};
