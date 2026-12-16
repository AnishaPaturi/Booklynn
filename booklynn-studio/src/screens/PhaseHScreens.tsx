import React, { useMemo, useRef, useState } from "react";
import { PLATFORM_ADAPTER_MATRIX } from "../adapters/expoContracts";
import { exportCsvRows, exportElementPngViaCanvas, exportJsonFile, exportTextFile, openPrintablePdfView } from "../adapters/exportAdapter";
import { SpeechRecognitionService } from "../adapters/speechService";
import { runBooklynnAiPrompt, type AiTurnResult } from "../ai/orchestrator";
import { ClayCard, ProvenanceBadge, SectionHeader, SyncStatusPill } from "../components/ClayUI";
import { layoutShelfPlacements as sortShelfFn, type ShelfSortKey as SKey } from "../core/bookshelfEngine";
import { computeAnalyticsSummary as getAnalytics } from "../core/analyticsEngine";
import { ALL_20_AI_MODULES } from "../models/screens";
import type { FigurineConfig, WidgetType } from "../models/types";
import { useBooklynn } from "../state/BooklynnContext";
import { SanctuaryCanvas3D } from "../three/SanctuaryCanvas3D";

const WIDGET_TYPES: WidgetType[] = [
  "Personal Bookshelf",
  "Currently Reading",
  "Currently Listening",
  "TBR Shelf",
  "Completed Shelf",
  "Favourites",
  "Combined Activity",
  "Reading Streak",
  "Annual Goal",
  "Reading Plant",
  "Daily Quote",
  "Voice Recorder",
  "Speech-to-Text",
  "Reading Calendar",
  "Achievements",
  "Reading Passport",
  "Quick Add Book",
  "Continue Reading",
  "Continue Listening",
];

export const PhaseHScreens: React.FC = () => {
  const {
    currentScreen,
    state,
    selectedShelfId,
    syncState,
    pendingOps,
    online,
    navigate,
    mutateState,
    syncNow,
    dark,
    showToast,
  } = useBooklynn();

  const activeBooks = useMemo(
    () => state.books.filter((b) => b.readingStatus !== "REMOVED" && !b.removedAt),
    [state.books]
  );

  // Screen 53 — Widget Gallery
  if (currentScreen === 53) {
    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Native Home-Screen Widget Gallery"
          subtitle="19 widget types · Native Android (Jetpack Glance) & iOS (WidgetKit + App Groups)"
          screenNumber={53}
          right={
            <>
              <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(54)}>Bookshelf Widget Studio</button>
              <button type="button" className="clay-btn" onClick={() => navigate(55)}>Activity & Voice Widgets</button>
            </>
          }
        />

        <ClayCard className="clay-recessed" style={{ fontSize: 13 }}>
          <strong>Honest Platform Note:</strong> PWA and Expo Go cannot install native OS home-screen widgets automatically. These previews configure the exact snapshot cache and deep-link metadata consumed by the Android Jetpack Glance and iOS WidgetKit native builds.
        </ClayCard>

        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(220px, 1fr))", gap: 12 }}>
          {WIDGET_TYPES.map((wt) => (
            <ClayCard key={wt} style={{ display: "grid", gap: 8 }}>
              <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--brass)" }}>SMALL · MEDIUM · LARGE</div>
              <strong className="font-serif" style={{ fontSize: 17 }}>{wt}</strong>
              <button
                type="button"
                className="clay-chip"
                onClick={() => navigate(wt.includes("Bookshelf") ? 54 : 55)}
              >
                Configure Preview
              </button>
            </ClayCard>
          ))}
        </div>
      </div>
    );
  }

  // Screen 54 — Bookshelf Widget Studio
  if (currentScreen === 54) {
    const shelf = state.shelves.find((s) => s.id === selectedShelfId) || state.shelves[0];
    const [size, setSize] = useState<"Small" | "Medium" | "Large">("Medium");
    const [showPlate, setShowPlate] = useState(true);
    const [snapshotUrl, setSnapshotUrl] = useState<string>("");
    const captureRef = useRef<(() => string | undefined) | null>(null);

    const captureSnapshot = () => {
      const dataUrl = captureRef.current?.();
      if (!dataUrl) return showToast("3D canvas not ready yet.");
      setSnapshotUrl(dataUrl);
      mutateState((p) => ({
        ...p,
        widgets: [
          {
            id: `wid-shelf-${shelf?.id || "main"}`,
            type: "Personal Bookshelf",
            size,
            shelfId: shelf?.id,
            cameraAngle: 0,
            zoom: 1,
            visibleLevels: shelf?.levels || 3,
            showNameplate: showPlate,
            theme: "match_app",
            snapshotDataUrl: dataUrl,
            snapshotRevision: (p.widgets[0]?.snapshotRevision || 0) + 1,
            updatedAt: new Date().toISOString(),
          },
          ...p.widgets.filter((w) => w.id !== `wid-shelf-${shelf?.id || "main"}`),
        ],
      }));
      showToast("Captured optimized 3D shelf snapshot for widget cache!");
    };

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader title="Bookshelf Widget Studio" subtitle="Render static 3D shelf snapshots (zero continuous WebGL in OS widgets)" screenNumber={54} />
        <ClayCard feature style={{ display: "grid", gap: 14 }}>
          <SanctuaryCanvas3D
            mode="sanctuary_home"
            shelf={shelf}
            books={activeBooks}
            sanctuary={state.sanctuary}
            dark={dark}
            height={290}
            onCaptureRef={(fn) => {
              captureRef.current = fn;
            }}
          />
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap", alignItems: "center" }}>
            {(["Small", "Medium", "Large"] as const).map((sz) => (
              <button key={sz} type="button" className={`clay-chip ${size === sz ? "active" : ""}`} onClick={() => setSize(sz)}>{sz}</button>
            ))}
            <button type="button" className={`clay-chip ${showPlate ? "active" : ""}`} onClick={() => setShowPlate(!showPlate)}>
              Nameplate: {showPlate ? "Shown" : "Hidden"}
            </button>
            <button type="button" className="clay-btn clay-btn-primary" onClick={captureSnapshot}>
              Render & Save Widget Snapshot
            </button>
          </div>

          {snapshotUrl && (
            <div className="clay-recessed" style={{ padding: 14 }}>
              <div className="font-mono-meta" style={{ fontSize: 11, marginBottom: 8 }}>
                CACHED {size.toUpperCase()} WIDGET PREVIEW · TAP OPENS “{shelf?.name}”
              </div>
              <img
                src={snapshotUrl}
                alt="Cached 3D Shelf Widget Snapshot"
                style={{
                  width: size === "Small" ? 180 : size === "Medium" ? 340 : 480,
                  maxWidth: "100%",
                  borderRadius: 18,
                  border: "2px solid var(--brass)",
                }}
              />
            </div>
          )}
        </ClayCard>
      </div>
    );
  }

  // Screen 55 — Reading, Listening & Dictation Widgets
  if (currentScreen === 55) {
    const curRead = activeBooks.find((b) => b.readingStatus === "CURRENTLY_READING") || activeBooks[0];
    const analytics = getAnalytics(activeBooks, state.sessions, state.accountPrefs.annualBookGoal);
    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader title="Reading, Listening & Dictation Widgets" subtitle="Interactive widget previews linked to exact workflows" screenNumber={55} />
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(240px, 1fr))", gap: 14 }}>
          <ClayCard>
            <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--oxblood)" }}>CURRENTLY READING WIDGET</div>
            <h3 className="font-serif" style={{ margin: "6px 0" }}>{curRead?.title}</h3>
            <div>{curRead?.progressPercent}% complete</div>
            <button type="button" className="clay-btn clay-btn-primary" style={{ marginTop: 10 }} onClick={() => navigate(26, { bookId: curRead?.id })}>Resume Exact Location</button>
          </ClayCard>
          <ClayCard>
            <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--forest)" }}>COMBINED ACTIVITY WIDGET</div>
            <div style={{ margin: "8px 0", fontSize: 14 }}>
              {analytics.pagesRead} pages · {analytics.actualListeningMinutes} min · {analytics.chaptersHeard} chapters
            </div>
            <button type="button" className="clay-btn" onClick={() => navigate(40)}>Open Stats</button>
          </ClayCard>
          <ClayCard>
            <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--brass)" }}>LIVE SPEECH-TO-TEXT WIDGET</div>
            <p style={{ fontSize: 13 }}>Opens microphone dictation only on explicit user interaction & permission.</p>
            <button type="button" className="clay-btn clay-btn-brass" onClick={() => navigate(66)}>Start Dictation</button>
          </ClayCard>
        </div>
      </div>
    );
  }

  // Screen 56 — Social Discovery
  if (currentScreen === 56) {
    const visibleProfiles = state.socialProfiles.filter((s) => !s.blocked);
    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader
          title="Social Discovery"
          subtitle="Connect with consenting readers who share your literary tastes"
          screenNumber={56}
          right={
            <button
              type="button"
              className={`clay-btn ${state.user.discoveryEnabled ? "clay-btn-forest" : ""}`}
              onClick={() => mutateState((p) => ({ ...p, user: { ...p.user, discoveryEnabled: !p.user.discoveryEnabled } }))}
            >
              My Discovery: {state.user.discoveryEnabled ? "Enabled" : "Disabled"}
            </button>
          }
        />
        {visibleProfiles.map((sp) => (
          <ClayCard key={sp.id} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 12 }}>
            <div>
              <div style={{ display: "flex", gap: 8, alignItems: "center" }}>
                <strong className="font-serif" style={{ fontSize: 19 }}>{sp.displayName}</strong>
                <ProvenanceBadge origin={sp.recordOrigin} />
              </div>
              <div className="font-mono-meta" style={{ fontSize: 12, color: "var(--text-meta)" }}>@{sp.username} · Fav: {sp.favoriteBook}</div>
              <p style={{ margin: "4px 0 0", fontSize: 13 }}>{sp.bio}</p>
            </div>
            <div style={{ display: "flex", gap: 8 }}>
              <button
                type="button"
                className={`clay-btn ${sp.following ? "clay-btn-forest" : "clay-btn-primary"}`}
                onClick={() =>
                  mutateState((p) => ({
                    ...p,
                    socialProfiles: p.socialProfiles.map((x) => (x.id === sp.id ? { ...x, following: !x.following } : x)),
                  }))
                }
              >
                {sp.following ? "Following" : "Follow"}
              </button>
              <button type="button" className="clay-btn" onClick={() => navigate(57)}>Visit 3D Sanctuary</button>
              <button
                type="button"
                className="clay-btn"
                onClick={() =>
                  mutateState((p) => ({
                    ...p,
                    socialProfiles: p.socialProfiles.map((x) => (x.id === sp.id ? { ...x, blocked: true } : x)),
                  }))
                }
              >
                Block
              </button>
            </div>
          </ClayCard>
        ))}
      </div>
    );
  }

  // Screen 57 — Community (Read-Only Shared 3D Sanctuaries + Spoiler Tap-to-Reveal)
  if (currentScreen === 57) {
    const friend = state.socialProfiles.find((s) => s.following && !s.blocked) || state.socialProfiles[0];
    const [revealedSpoiler, setRevealedSpoiler] = useState(false);

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader title="Community" subtitle="Shared read-only 3D sanctuaries & spoiler-protected reflections" screenNumber={57} />
        {friend && (
          <ClayCard feature style={{ display: "grid", gap: 12 }}>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
              <div>
                <h3 className="font-serif" style={{ margin: 0 }}>{friend.sanctuaryConfig.nameplate}</h3>
                <div style={{ fontSize: 13, color: "var(--text-meta)" }}>
                  Read-only visit to @{friend.username}’s sanctuary (orbit & inspect permitted)
                </div>
              </div>
              <ProvenanceBadge origin={friend.recordOrigin} />
            </div>
            <SanctuaryCanvas3D mode="sanctuary_home" shelf={state.shelves[0]} books={activeBooks} sanctuary={friend.sanctuaryConfig} dark={dark} height={260} />
            <div className="clay-recessed" style={{ padding: 12 }}>
              <strong>@{friend.username}</strong> shared a note on <em>{friend.favoriteBook}</em>:
              {!revealedSpoiler ? (
                <button type="button" className="clay-chip" style={{ marginLeft: 10 }} onClick={() => setRevealedSpoiler(true)}>
                  Spoiler Protected · Tap to Reveal
                </button>
              ) : (
                <p style={{ margin: "6px 0 0", fontSize: 13 }}>“The realization about the statues in the vestibule gave me chills.”</p>
              )}
            </div>
          </ClayCard>
        )}
      </div>
    );
  }

  // Screen 58 — Book Clubs & Buddy Reading
  if (currentScreen === 58) {
    const club = state.clubs[0];
    const [newClubName, setNewClubName] = useState("");
    const [msgText, setMsgText] = useState("");
    const [isSpoiler, setIsSpoiler] = useState(false);

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader title="Book Clubs & Buddy Reading" subtitle="Shared 3D club room, voting & chapter-locked discussions" screenNumber={58} />
        {club && (
          <ClayCard feature style={{ display: "grid", gap: 14 }}>
            <div style={{ display: "flex", justifyContent: "space-between", flexWrap: "wrap", gap: 10 }}>
              <div>
                <h2 className="font-serif" style={{ margin: 0 }}>{club.name}</h2>
                <div style={{ fontSize: 13, color: "var(--text-meta)" }}>
                  Reading: <strong>{club.currentBookTitle}</strong> · {club.scheduleLabel} · {club.memberNames.length} readers
                </div>
              </div>
            </div>
            <SanctuaryCanvas3D mode="sanctuary_home" shelf={state.shelves[1]} books={activeBooks.slice(0, 4)} sanctuary={state.sanctuary} dark={dark} height={220} />

            <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
              {club.candidates.map((cand, i) => (
                <button
                  key={cand.title}
                  type="button"
                  className="clay-btn"
                  onClick={() =>
                    mutateState((p) => ({
                      ...p,
                      clubs: p.clubs.map((c) =>
                        c.id === club.id
                          ? { ...c, candidates: c.candidates.map((x, idx) => (idx === i ? { ...x, votes: x.votes + 1 } : x)) }
                          : c
                      ),
                    }))
                  }
                >
                  Vote: {cand.title} ({cand.votes})
                </button>
              ))}
            </div>

            <div style={{ display: "grid", gap: 8 }}>
              {club.discussions.map((d) => (
                <div key={d.id} className="clay-recessed" style={{ padding: 10 }}>
                  <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--brass)" }}>
                    {d.chapter} · {d.authorName} {d.spoilerLocked ? "· SPOILER TAGGED" : ""}
                  </div>
                  <div style={{ fontSize: 14 }}>{d.message}</div>
                </div>
              ))}
            </div>

            <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
              <input className="clay-input" style={{ flex: 1 }} placeholder="Post chapter discussion…" value={msgText} onChange={(e) => setMsgText(e.target.value)} />
              <label style={{ display: "flex", alignItems: "center", gap: 4, fontSize: 13 }}>
                <input type="checkbox" checked={isSpoiler} onChange={(e) => setIsSpoiler(e.target.checked)} /> Spoiler
              </label>
              <button
                type="button"
                className="clay-btn clay-btn-primary"
                onClick={() => {
                  if (!msgText.trim()) return;
                  mutateState((p) => ({
                    ...p,
                    clubs: p.clubs.map((c) =>
                      c.id === club.id
                        ? {
                            ...c,
                            discussions: [
                              ...c.discussions,
                              {
                                id: `disc-${Date.now()}`,
                                chapter: "Current Chapter",
                                authorName: p.user.displayName,
                                message: msgText.trim(),
                                spoilerLocked: isSpoiler,
                                createdAt: new Date().toISOString(),
                              },
                            ],
                          }
                        : c
                    ),
                  }));
                  setMsgText("");
                }}
              >
                Post
              </button>
            </div>
          </ClayCard>
        )}

        <ClayCard style={{ display: "flex", gap: 8 }}>
          <input className="clay-input" placeholder="Create new book club name" value={newClubName} onChange={(e) => setNewClubName(e.target.value)} />
          <button
            type="button"
            className="clay-btn clay-btn-forest"
            onClick={() => {
              if (!newClubName.trim()) return;
              mutateState((p) => ({
                ...p,
                clubs: [
                  {
                    id: `club-${Date.now()}`,
                    name: newClubName.trim(),
                    isPrivate: true,
                    currentBookTitle: activeBooks[0]?.title || "Fourth Wing",
                    currentBookAuthor: activeBooks[0]?.author || "Rebecca Yarros",
                    scheduleLabel: "Weekly chapters",
                    memberNames: [p.user.displayName],
                    candidates: [],
                    discussions: [],
                  },
                  ...p.clubs,
                ],
              }));
              setNewClubName("");
              showToast("Created new Book Club.");
            }}
          >
            Create Club
          </button>
        </ClayCard>
      </div>
    );
  }

  // Screen 59 — Notification Centre
  if (currentScreen === 59) {
    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader
          title="Notification Centre"
          subtitle={`${state.notifications.filter((n) => !n.read).length} unread alerts`}
          screenNumber={59}
          right={
            <button
              type="button"
              className="clay-btn"
              onClick={() =>
                mutateState((p) => ({ ...p, notifications: p.notifications.map((n) => ({ ...n, read: true })) }))
              }
            >
              Mark All as Read
            </button>
          }
        />
        {state.notifications.map((n) => (
          <ClayCard key={n.id} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 12, opacity: n.read ? 0.72 : 1 }}>
            <div>
              <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--brass)" }}>{n.category.toUpperCase()}</div>
              <strong>{n.title}</strong>
              <p style={{ margin: "4px 0 0", fontSize: 13 }}>{n.body}</p>
            </div>
            <div style={{ display: "flex", gap: 8 }}>
              {n.targetScreen && (
                <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(n.targetScreen!, { bookId: n.targetId })}>
                  Open
                </button>
              )}
              <button
                type="button"
                className="clay-btn"
                onClick={() => mutateState((p) => ({ ...p, notifications: p.notifications.filter((x) => x.id !== n.id) }))}
              >
                Dismiss
              </button>
            </div>
          </ClayCard>
        ))}
      </div>
    );
  }

  // Screen 60 — Sharing & Export
  if (currentScreen === 60) {
    const [format, setFormat] = useState<"PNG" | "PDF" | "CSV" | "JSON" | "TXT">("PNG");
    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader title="Sharing & Export Studio" subtitle="Showcases, Reviews, Quotes, Identity Cards, Passport & Archives" screenNumber={60} />
        <ClayCard feature style={{ display: "grid", gap: 14 }}>
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
            {(["PNG", "PDF", "CSV", "JSON", "TXT"] as const).map((f) => (
              <button key={f} type="button" className={`clay-chip ${format === f ? "active" : ""}`} onClick={() => setFormat(f)}>{f}</button>
            ))}
          </div>
          <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
            <button
              type="button"
              className="clay-btn clay-btn-primary"
              onClick={() => {
                if (format === "PNG") {
                  exportElementPngViaCanvas(
                    (ctx, w, h) => {
                      ctx.fillStyle = "#FBF8F3";
                      ctx.fillRect(0, 0, w, h);
                      ctx.strokeStyle = "#C29B47";
                      ctx.lineWidth = 8;
                      ctx.strokeRect(18, 18, w - 36, h - 36);
                      ctx.fillStyle = "#6B2D25";
                      ctx.font = "bold 36px Georgia, serif";
                      ctx.fillText(state.user.displayName, 48, 88);
                      ctx.fillStyle = "#241812";
                      ctx.font = "22px Georgia, serif";
                      ctx.fillText(`${state.user.avatarTitle} · ${activeBooks.length} Books in Sanctuary`, 48, 134);
                    },
                    840,
                    440,
                    "booklynn-identity-card.png"
                  );
                } else if (format === "PDF") {
                  openPrintablePdfView("Booklynn Export", `<h1>${state.sanctuary.nameplate}</h1><p>${activeBooks.length} books</p>`);
                } else if (format === "CSV") {
                  exportCsvRows(["Title", "Author", "Status"], activeBooks.map((b) => [b.title, b.author, b.readingStatus]), "booklynn-catalogue.csv");
                } else if (format === "JSON") {
                  exportJsonFile(state, "booklynn-full-backup.json");
                } else {
                  exportTextFile(state.transcriptions.map((t) => `# ${t.title}\n${t.currentEditedText}`).join("\n\n"), "booklynn-transcripts.txt");
                }
                showToast(`Exported ${format} artifact.`);
              }}
            >
              Export Identity Card / Library ({format})
            </button>
          </div>
        </ClayCard>
      </div>
    );
  }

  // Screen 61 — Central Booklynn AI (All 20 Modules + Voice Input + Function Calling)
  if (currentScreen === 61) {
    const [promptText, setPromptText] = useState("");
    const [messages, setMessages] = useState<Array<{ role: "user" | "ai"; text: string; result?: AiTurnResult }>>([
      {
        role: "ai",
        text: "Welcome to Central Booklynn AI. I connect all 20 literary modules using validated function calls—ask me to sort your shelf by colour, find a voice transcript, recommend from your TBR, style your sanctuary, or create an illustrated review.",
      },
    ]);
    const [dictating, setDictating] = useState(false);
    const speechRef = useRef(new SpeechRecognitionService());

    const submitPrompt = async () => {
      const q = promptText.trim();
      if (!q) return;
      setPromptText("");
      setMessages((m) => [...m, { role: "user", text: q }]);
      const result = await runBooklynnAiPrompt(q, {
        books: activeBooks,
        shelves: state.shelves,
        transcriptions: state.transcriptions,
        highlights: state.highlights,
        notes: state.notes,
        sessions: state.sessions,
        goals: state.goals,
        sanctuary: state.sanctuary,
        characters: state.characters,
        spoilerProtection: state.accountPrefs.aiSpoilerProtection,
        aiEnabled: state.accountPrefs.aiEnabled,
        allowExternalProcessing: state.accountPrefs.aiAllowExternalProcessing,
      });
      setMessages((m) => [...m, { role: "ai", text: result.reply, result }]);
    };

    const toggleDictateQuery = () => {
      if (dictating) {
        speechRef.current.stop();
        setDictating(false);
        return;
      }
      setDictating(true);
      speechRef.current.start(
        { language: state.accountPrefs.speechLanguage, spokenCommands: state.accountPrefs.spokenCommandsEnabled },
        {
          onStateChange: () => {},
          onInterim: () => {},
          onFinal: (_id, txt) => setPromptText((p) => (p ? `${p} ${txt}` : txt)),
          onError: (_c, msg) => {
            setDictating(false);
            showToast(msg);
          },
        }
      );
    };

    const approveProposal = (res: AiTurnResult) => {
      if (!res.proposal) return;
      const { kind, payload } = res.proposal;
      if (kind === "sort_shelf") {
        const shelfId = String(payload.shelfId || state.shelves[0]?.id);
        const sortBy = String(payload.sortBy || "colour") as SKey;
        mutateState((p) => ({
          ...p,
          shelves: p.shelves.map((s) =>
            s.id === shelfId ? { ...s, placements: sortShelfFn(s, activeBooks, sortBy) } : s
          ),
        }));
        showToast(`Approved & applied shelf sort (${sortBy}).`);
      } else if (kind === "update_sanctuary") {
        mutateState((p) => ({ ...p, sanctuary: { ...p.sanctuary, ...(payload as Partial<typeof p.sanctuary>) } }));
        showToast("Approved & updated sanctuary ambience.");
      } else if (kind === "update_figurine") {
        mutateState((p) => ({
          ...p,
          shelves: p.shelves.map((s, idx) =>
            idx === 0
              ? { ...s, figurines: s.figurines.map((f, fi) => (fi === 0 ? { ...f, ...(payload as Partial<FigurineConfig>) } : f)) }
              : s
          ),
        }));
        showToast("Approved & updated 3D figurine.");
      } else if (kind === "create_review") {
        navigate(28, { bookId: String(payload.bookId || "") });
      }
    };

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Central Booklynn AI"
          subtitle="Unified orchestrator across all 20 AI modules with validated function calling"
          screenNumber={61}
          right={<button type="button" className="clay-btn" onClick={() => navigate(71)}>AI Preferences & Status</button>}
        />

        <ClayCard feature style={{ display: "grid", gap: 12 }}>
          <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
            {[
              "Sort my fantasy shelf by colour",
              "Find what I dictated after Chapter 15",
              "Use the thoughts I dictated to create a review of Fourth Wing",
              "Recommend a book from my TBR",
              "Make him sit on the shelf edge with his legs hanging down",
              "Make my library look like an autumn evening",
            ].map((sampleQ) => (
              <button key={sampleQ} type="button" className="clay-chip" onClick={() => setPromptText(sampleQ)}>
                {sampleQ}
              </button>
            ))}
          </div>

          <div style={{ display: "grid", gap: 10, maxHeight: 380, overflowY: "auto", padding: "4px 2px" }}>
            {messages.map((m, idx) => (
              <div
                key={idx}
                className={m.role === "user" ? "clay-card" : "clay-recessed"}
                style={{
                  padding: 14,
                  alignSelf: m.role === "user" ? "end" : "start",
                  borderLeft: m.role === "ai" ? "4px solid var(--brass)" : undefined,
                }}
              >
                <div style={{ fontSize: 14 }}>{m.text}</div>
                {m.result && (
                  <div style={{ marginTop: 8, display: "grid", gap: 8 }}>
                    <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--text-meta)" }}>
                      {m.result.providerUsed} · {m.result.modulesInvoked.join(" + ")}
                      {m.result.functionCallsExecuted.length > 0 ? ` · fn(${m.result.functionCallsExecuted.join(", ")})` : ""}
                    </div>
                    {m.result.proposal && (
                      <div style={{ display: "flex", gap: 8, alignItems: "center", flexWrap: "wrap" }}>
                        <button type="button" className="clay-btn clay-btn-primary" onClick={() => approveProposal(m.result!)}>
                          Approve & Apply: {m.result.proposal.label}
                        </button>
                      </div>
                    )}
                    {m.result.matchedRecords?.map((rec) => (
                      <button
                        key={rec.title}
                        type="button"
                        className="clay-chip"
                        onClick={() => navigate(rec.screenNumber, { bookId: rec.id, transcriptionId: rec.id })}
                      >
                        Open: {rec.title}
                      </button>
                    ))}
                  </div>
                )}
              </div>
            ))}
          </div>

          <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
            <input
              className="clay-input"
              style={{ flex: 1, minWidth: 220 }}
              placeholder="Ask Booklynn AI or dictate your request…"
              value={promptText}
              onChange={(e) => setPromptText(e.target.value)}
              onKeyDown={(e) => e.key === "Enter" && submitPrompt()}
            />
            <button type="button" className={`clay-btn ${dictating ? "clay-btn-primary" : ""}`} onClick={toggleDictateQuery}>
              {dictating ? "Stop Dictation" : "Dictate Prompt"}
            </button>
            <button type="button" className="clay-btn clay-btn-forest" onClick={submitPrompt}>
              Send
            </button>
          </div>
        </ClayCard>

        <ClayCard>
          <h3 className="font-serif" style={{ margin: "0 0 10px" }}>20 Integrated AI Modules</h3>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(220px, 1fr))", gap: 8 }}>
            {ALL_20_AI_MODULES.map((mod) => (
              <div key={mod.id} className="clay-recessed" style={{ padding: 10, fontSize: 12 }}>
                <strong>{String(mod.id).padStart(2, "0")}. {mod.name}</strong>
                <div style={{ color: "var(--text-meta)" }}>{mod.description}</div>
              </div>
            ))}
          </div>
        </ClayCard>
      </div>
    );
  }

  // Screen 62 — Backup, Recovery & Offline
  if (currentScreen === 62) {
    const trash = state.books.filter((b) => b.readingStatus === "REMOVED" || b.removedAt);
    const drafts = state.transcriptions.filter((t) => t.isDraft);
    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Backup, Recovery & Synchronization"
          subtitle="Genuine sync states, outbox queue & 30-day recovery"
          screenNumber={62}
          right={<SyncStatusPill state={syncState} onClick={syncNow} />}
        />

        <ClayCard feature style={{ display: "grid", gap: 12 }}>
          <div style={{ display: "flex", justifyContent: "space-between", flexWrap: "wrap", gap: 10 }}>
            <div>
              <div className="font-mono-meta" style={{ fontSize: 12, color: "var(--brass)" }}>
                CONNECTION: {online ? "ONLINE" : "OFFLINE"} · SERVER REV: {state.serverRevision}
              </div>
              <div style={{ fontSize: 14 }}>
                Pending queued operations: <strong>{pendingOps.length}</strong>
              </div>
            </div>
            <div style={{ display: "flex", gap: 8 }}>
              <button type="button" className="clay-btn clay-btn-primary" onClick={syncNow}>Sync Now</button>
              <button type="button" className="clay-btn" onClick={() => exportJsonFile(state, "booklynn-manual-backup.json")}>
                Download Manual JSON Backup
              </button>
            </div>
          </div>
          <p style={{ margin: 0, fontSize: 12, color: "var(--text-meta)" }}>
            Note: Synchronization keeps devices aligned; use Manual Export for an independently verified offline archive.
          </p>
        </ClayCard>

        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(260px, 1fr))", gap: 16 }}>
          <ClayCard>
            <h3 className="font-serif" style={{ margin: "0 0 8px" }}>30-Day Recently Removed ({trash.length})</h3>
            {trash.length === 0 ? (
              <p style={{ margin: 0, color: "var(--text-meta)", fontSize: 13 }}>No removed books awaiting recovery.</p>
            ) : (
              trash.map((b) => (
                <div key={b.id} style={{ display: "flex", justifyContent: "space-between", marginBottom: 6 }}>
                  <span>{b.title}</span>
                  <button
                    type="button"
                    className="clay-chip"
                    onClick={() => mutateState((p) => ({ ...p, books: p.books.map((x) => (x.id === b.id ? { ...x, readingStatus: "TBR", removedAt: undefined } : x)) }))}
                  >
                    Restore
                  </button>
                </div>
              ))
            )}
          </ClayCard>

          <ClayCard>
            <h3 className="font-serif" style={{ margin: "0 0 8px" }}>Recoverable Transcription Drafts ({drafts.length})</h3>
            {drafts.length === 0 ? (
              <p style={{ margin: 0, color: "var(--text-meta)", fontSize: 13 }}>All dictation drafts are finalized.</p>
            ) : (
              drafts.map((d) => (
                <div key={d.documentId} style={{ display: "flex", justifyContent: "space-between", marginBottom: 6 }}>
                  <span>{d.title}</span>
                  <button type="button" className="clay-chip" onClick={() => navigate(66, { transcriptionId: d.documentId })}>
                    Resume Draft
                  </button>
                </div>
              ))
            )}
          </ClayCard>
        </div>
      </div>
    );
  }

  // Screen 63 — Help, Exhibition, Postcards & Share-to-Booklynn
  const [postcardQuote, setPostcardQuote] = useState(state.highlights[0]?.quoteText || "Every story deserves a place.");
  return (
    <div style={{ display: "grid", gap: 18 }}>
      <SectionHeader title="Help, Platform Matrix & Creative Features" subtitle="Architecture transparency, Virtual Exhibition & Literary Postcards" screenNumber={63} />

      <ClayCard feature style={{ display: "grid", gap: 10 }}>
        <h3 className="font-serif" style={{ margin: 0 }}>Literary Postcard Studio</h3>
        <input className="clay-input" value={postcardQuote} onChange={(e) => setPostcardQuote(e.target.value)} />
        <button
          type="button"
          className="clay-btn clay-btn-brass"
          style={{ width: "fit-content" }}
          onClick={() =>
            exportElementPngViaCanvas(
              (ctx, w, h) => {
                ctx.fillStyle = "#F4EFE6";
                ctx.fillRect(0, 0, w, h);
                ctx.strokeStyle = "#6B2D25";
                ctx.lineWidth = 6;
                ctx.strokeRect(16, 16, w - 32, h - 32);
                ctx.fillStyle = "#241812";
                ctx.font = "italic 24px Georgia, serif";
                ctx.fillText(`“${postcardQuote.slice(0, 56)}”`, 48, 150);
                ctx.fillStyle = "#7A685A";
                ctx.font = "16px sans-serif";
                ctx.fillText(`— ${state.user.displayName} · Booklynn Postcard`, 48, 220);
              },
              780,
              360,
              "booklynn-postcard.png"
            )
          }
        >
          Export Literary Postcard (PNG)
        </button>
      </ClayCard>

      <ClayCard style={{ overflowX: "auto" }}>
        <h3 className="font-serif" style={{ margin: "0 0 10px" }}>Honest Native & PWA Adapter Matrix</h3>
        <table style={{ width: "100%", borderCollapse: "collapse", fontSize: 12 }}>
          <thead>
            <tr style={{ textAlign: "left", borderBottom: "1px solid var(--border-clay)" }}>
              <th style={{ padding: 8 }}>Platform</th>
              <th style={{ padding: 8 }}>Live Speech</th>
              <th style={{ padding: 8 }}>Folder Scanner</th>
              <th style={{ padding: 8 }}>Widgets</th>
            </tr>
          </thead>
          <tbody>
            {PLATFORM_ADAPTER_MATRIX.map((row) => (
              <tr key={row.platform} style={{ borderBottom: "1px solid var(--border-clay)" }}>
                <td style={{ padding: 8, fontWeight: 600 }}>{row.platform}</td>
                <td style={{ padding: 8 }}>{row.liveSpeechStreaming}</td>
                <td style={{ padding: 8 }}>{row.folderScanning}</td>
                <td style={{ padding: 8 }}>{row.homeScreenWidgets}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </ClayCard>
    </div>
  );
};
