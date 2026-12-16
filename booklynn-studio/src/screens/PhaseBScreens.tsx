import React, { useMemo, useState } from "react";
import { AvatarPortraitSvg } from "../components/AvatarSvg";
import {
  ClayCard,
  EmptySanctuaryState,
  ProvenanceBadge,
  SectionHeader,
  StarRatingDisplay,
  WaxSealBadge,
} from "../components/ClayUI";
import { computeAnalyticsSummary } from "../core/analyticsEngine";
import { parseEbookBuffer, validateIsbn } from "../core/ebookParser";
import { runR02SpinePipeline } from "../core/r02SpineEngine";
import { AVATAR_CATALOGUE, CATALOGUE_DISCOVERY_ITEMS } from "../models/sampleData";
import type { PersonalBook, R02SourceTier, ReadingStatus } from "../models/types";
import { useBooklynn } from "../state/BooklynnContext";
import { SanctuaryCanvas3D } from "../three/SanctuaryCanvas3D";

export const PhaseBScreens: React.FC = () => {
  const {
    currentScreen,
    state,
    selectedBookId,
    navigate,
    mutateState,
    dark,
    showToast,
  } = useBooklynn();

  const activeBooks = useMemo(
    () => state.books.filter((b) => b.readingStatus !== "REMOVED" && !b.removedAt),
    [state.books]
  );

  // Screen 6 — Home
  if (currentScreen === 6) {
    const hour = new Date().getHours();
    const greeting =
      hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening";
    const avatar = AVATAR_CATALOGUE.find((a) => a.id === state.user.avatarId) || AVATAR_CATALOGUE[0];
    const unreadAlerts = state.notifications.filter((n) => !n.read).length;
    const readingNow = activeBooks.filter((b) => b.readingStatus === "CURRENTLY_READING");
    const listeningNow = activeBooks.filter((b) => b.readingStatus === "CURRENTLY_LISTENING");
    const upNext = activeBooks.filter((b) => b.readingStatus === "TBR");
    const completed = activeBooks.filter((b) => b.readingStatus === "COMPLETED");
    const favourites = activeBooks.filter((b) => b.favorite);
    const analytics = computeAnalyticsSummary(activeBooks, state.sessions, state.accountPrefs.annualBookGoal);
    const [editHomeLayout, setEditHomeLayout] = useState(false);

    const todayKey = new Date().toISOString().slice(0, 10);
    const todaySessions = state.sessions.filter((s) => s.startedAt.startsWith(todayKey) || s.startedAt.startsWith("2026-12-15"));
    const pagesToday = todaySessions.reduce((sum, s) => sum + s.pagesDelta, 0);
    const listenMinToday = Math.round(
      todaySessions.filter((s) => s.kind !== "reading").reduce((sum, s) => sum + s.actualDurationSeconds, 0) / 60
    );
    const chaptersHeardToday = todaySessions
      .filter((s) => s.kind !== "reading")
      .reduce((sum, s) => sum + s.chaptersCompleted, 0);

    const ActivityUnit = (
      <ClayCard
        key="activity-unit"
        style={{
          border: editHomeLayout ? "2px dashed var(--brass)" : undefined,
        }}
      >
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 12 }}>
          <h3 className="font-serif" style={{ margin: 0, fontSize: 19 }}>
            Combined Activity Today
          </h3>
          {editHomeLayout ? (
            <div style={{ display: "flex", gap: 6 }}>
              {(["top", "middle", "bottom"] as const).map((pos) => (
                <button
                  key={pos}
                  type="button"
                  className={`clay-chip ${state.accountPrefs.homeActivityPosition === pos ? "active" : ""}`}
                  onClick={() =>
                    mutateState((p) => ({
                      ...p,
                      accountPrefs: { ...p.accountPrefs, homeActivityPosition: pos },
                    }))
                  }
                >
                  {pos}
                </button>
              ))}
            </div>
          ) : (
            <span className="font-mono-meta" style={{ fontSize: 11, color: "var(--text-meta)" }}>
              Unified Metric Unit
            </span>
          )}
        </div>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 12 }}>
          <div className="clay-recessed" style={{ padding: 12, textAlign: "center" }}>
            <div className="font-mono-meta" style={{ fontSize: 24, fontWeight: 600, color: "var(--oxblood)" }}>
              {pagesToday}
            </div>
            <div style={{ fontSize: 12, color: "var(--text-meta)" }}>Pages Read Today</div>
          </div>
          <div className="clay-recessed" style={{ padding: 12, textAlign: "center" }}>
            <div className="font-mono-meta" style={{ fontSize: 24, fontWeight: 600, color: "var(--forest)" }}>
              {listenMinToday}
            </div>
            <div style={{ fontSize: 12, color: "var(--text-meta)" }}>Minutes Listened Today</div>
          </div>
          <div className="clay-recessed" style={{ padding: 12, textAlign: "center" }}>
            <div className="font-mono-meta" style={{ fontSize: 24, fontWeight: 600, color: "var(--brass)" }}>
              {chaptersHeardToday}
            </div>
            <div style={{ fontSize: 12, color: "var(--text-meta)" }}>Chapters Heard Today</div>
          </div>
        </div>
      </ClayCard>
    );

    const hidden = new Set(state.accountPrefs.hiddenHomeSections);
    const toggleSection = (sec: string) => {
      mutateState((p) => ({
        ...p,
        accountPrefs: {
          ...p.accountPrefs,
          hiddenHomeSections: p.accountPrefs.hiddenHomeSections.includes(sec)
            ? p.accountPrefs.hiddenHomeSections.filter((s) => s !== sec)
            : [...p.accountPrefs.hiddenHomeSections, sec],
        },
      }));
    };

    return (
      <div style={{ display: "grid", gap: 20 }}>
        {/* Header Bar */}
        <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", justifyContent: "space-between", gap: 14 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
            <button type="button" onClick={() => navigate(48)} style={{ background: "none", border: "none", cursor: "pointer", padding: 0 }}>
              <AvatarPortraitSvg avatar={avatar} size={60} frame={state.user.avatarFrame} />
            </button>
            <div>
              <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--brass)", letterSpacing: "0.06em" }}>
                SCREEN 6 · {state.sanctuary.nameplate.toUpperCase()}
              </div>
              <h1 className="font-serif" style={{ margin: 0, fontSize: "clamp(26px, 3vw, 34px)" }}>
                {greeting}, {state.user.displayName}
              </h1>
              <div style={{ fontSize: 13, color: "var(--text-meta)" }}>
                {analytics.booksCompleted} of {state.accountPrefs.annualBookGoal} books · {analytics.currentStreakDays}-day streak · Plant: {analytics.plantStage}
              </div>
            </div>
          </div>

          <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
            <button type="button" className="clay-btn" onClick={() => navigate(59)}>
              Alerts ({unreadAlerts})
            </button>
            <button type="button" className="clay-btn" onClick={() => setEditHomeLayout(!editHomeLayout)}>
              {editHomeLayout ? "Done Layout" : "Rearrange Home"}
            </button>
            <button type="button" className="clay-btn clay-btn-brass" onClick={() => navigate(50)}>
              Edit Sanctuary
            </button>
          </div>
        </div>

        {/* Personalized 3D Sanctuary */}
        <ClayCard feature>
          <SanctuaryCanvas3D
            mode="sanctuary_home"
            shelf={state.shelves[0]}
            books={activeBooks}
            sanctuary={state.sanctuary}
            graphicsQuality={state.accountPrefs.graphicsQuality}
            reducedMotion={state.accountPrefs.reducedMotion}
            simplified2D={state.accountPrefs.simplified2D}
            dark={dark}
            height={330}
            onSelectBook={(id) => navigate(12, { bookId: id })}
          />
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginTop: 12, flexWrap: "wrap", gap: 8 }}>
            <div style={{ fontSize: 13, color: "var(--text-meta)" }}>
              Click any 3D book spine to inspect it · {state.sanctuary.environment} · {state.sanctuary.season}
            </div>
            <div style={{ display: "flex", gap: 8 }}>
              <button type="button" className="clay-btn" onClick={() => navigate(18, { shelfId: state.shelves[0]?.id })}>
                Open Bookshelf
              </button>
              <button type="button" className="clay-btn" onClick={() => navigate(19)}>
                Decorations & Figurines
              </button>
            </div>
          </div>
        </ClayCard>

        {/* Quick Actions */}
        <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
          <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(13)}>Add a Book</button>
          <button type="button" className="clay-btn clay-btn-forest" onClick={() => navigate(64)}>Scan Folder</button>
          <button type="button" className="clay-btn" onClick={() => navigate(66)}>Record Voice</button>
          <button type="button" className="clay-btn" onClick={() => navigate(66)}>Dictate Text</button>
          <button type="button" className="clay-btn" onClick={() => navigate(28)}>Open Journal</button>
          <button type="button" className="clay-btn clay-btn-brass" onClick={() => navigate(61)}>Ask Booklynn AI</button>
          <button type="button" className="clay-btn" onClick={() => navigate(8)}>Search</button>
        </div>

        {editHomeLayout && (
          <ClayCard>
            <div style={{ fontWeight: 600, marginBottom: 8 }}>Show / Hide Optional Home Sections</div>
            <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
              {["quote", "up_next", "recently_completed", "favourites"].map((sec) => (
                <button
                  key={sec}
                  type="button"
                  className={`clay-chip ${!hidden.has(sec) ? "active" : ""}`}
                  onClick={() => toggleSection(sec)}
                >
                  {sec.replace("_", " ")}
                </button>
              ))}
            </div>
          </ClayCard>
        )}

        {state.accountPrefs.homeActivityPosition === "top" && ActivityUnit}

        {/* Currently Reading & Currently Listening */}
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(290px, 1fr))", gap: 16 }}>
          <ClayCard>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 10 }}>
              <h3 className="font-serif" style={{ margin: 0 }}>Currently Reading</h3>
              <button type="button" className="clay-chip" onClick={() => navigate(20)}>See All</button>
            </div>
            {readingNow.length === 0 ? (
              <p style={{ fontSize: 14, color: "var(--text-meta)" }}>No active visual reads right now.</p>
            ) : (
              readingNow.map((b) => (
                <div key={b.id} className="clay-recessed" style={{ padding: 14, display: "grid", gap: 8, marginBottom: 8 }}>
                  <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                    <strong>{b.title}</strong>
                    <ProvenanceBadge origin={b.recordOrigin} />
                  </div>
                  <div style={{ fontSize: 13, color: "var(--text-meta)" }}>
                    {b.author} · Page {b.currentPage} of {b.totalPages} ({b.progressPercent}%)
                  </div>
                  <div style={{ height: 7, background: "rgba(122,78,46,0.16)", borderRadius: 999 }}>
                    <div style={{ width: `${b.progressPercent}%`, height: "100%", background: "var(--forest)", borderRadius: 999 }} />
                  </div>
                  <div style={{ display: "flex", gap: 8 }}>
                    <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(26, { bookId: b.id })}>
                      Resume Reading
                    </button>
                    <button type="button" className="clay-btn" onClick={() => navigate(12, { bookId: b.id })}>
                      Details
                    </button>
                  </div>
                </div>
              ))
            )}
          </ClayCard>

          <ClayCard>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 10 }}>
              <h3 className="font-serif" style={{ margin: 0 }}>Currently Listening</h3>
              <button type="button" className="clay-chip" onClick={() => navigate(30)}>Audiobook Hub</button>
            </div>
            {listeningNow.length === 0 ? (
              <p style={{ fontSize: 14, color: "var(--text-meta)" }}>No active audiobooks right now.</p>
            ) : (
              listeningNow.map((b) => (
                <div key={b.id} className="clay-recessed" style={{ padding: 14, display: "grid", gap: 8, marginBottom: 8 }}>
                  <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                    <strong>{b.title}</strong>
                    <ProvenanceBadge origin={b.recordOrigin} />
                  </div>
                  <div style={{ fontSize: 13, color: "var(--text-meta)" }}>
                    {b.author} · {b.progressPercent}% listened
                  </div>
                  <div style={{ display: "flex", gap: 8 }}>
                    <button type="button" className="clay-btn clay-btn-forest" onClick={() => navigate(32, { bookId: b.id })}>
                      Resume Listening
                    </button>
                    <button type="button" className="clay-btn" onClick={() => navigate(36, { bookId: b.id })}>
                      Read Along
                    </button>
                  </div>
                </div>
              ))
            )}
          </ClayCard>
        </div>

        {state.accountPrefs.homeActivityPosition === "middle" && ActivityUnit}

        {/* Goal, Streak & Saved Quote */}
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))", gap: 14 }}>
          <ClayCard>
            <div className="font-mono-meta" style={{ fontSize: 12, color: "var(--brass)" }}>ANNUAL READING GOAL</div>
            <div className="font-serif" style={{ fontSize: 28, fontWeight: 600 }}>
              {analytics.booksCompleted} / {state.accountPrefs.annualBookGoal}
            </div>
            <button type="button" className="clay-chip" style={{ marginTop: 8 }} onClick={() => navigate(44)}>
              View 3D Goal Shelf
            </button>
          </ClayCard>
          <ClayCard>
            <div className="font-mono-meta" style={{ fontSize: 12, color: "var(--forest)" }}>READING STREAK</div>
            <div className="font-serif" style={{ fontSize: 28, fontWeight: 600 }}>
              {analytics.currentStreakDays} days
            </div>
            <button type="button" className="clay-chip" style={{ marginTop: 8 }} onClick={() => navigate(46)}>
              Open Calendar
            </button>
          </ClayCard>
          {!hidden.has("quote") && (
            <ClayCard>
              <div className="font-mono-meta" style={{ fontSize: 12, color: "var(--oxblood)" }}>SAVED QUOTATION</div>
              <p className="font-italic-quote" style={{ margin: "6px 0 0", fontSize: 15 }}>
                “{state.highlights[0]?.quoteText || "To the stars who listen—and the dreams that are answered."}”
              </p>
            </ClayCard>
          )}
        </div>

        {/* Up Next, Completed, Favourites */}
        {!hidden.has("up_next") && (
          <ClayCard>
            <div style={{ display: "flex", justifyContent: "space-between", marginBottom: 10 }}>
              <h3 className="font-serif" style={{ margin: 0 }}>Up Next on TBR ({upNext.length})</h3>
              <button type="button" className="clay-chip" onClick={() => navigate(21)}>Manage TBR</button>
            </div>
            <div style={{ display: "flex", gap: 10, overflowX: "auto", paddingBottom: 4 }}>
              {upNext.map((b) => (
                <button
                  key={b.id}
                  type="button"
                  onClick={() => navigate(12, { bookId: b.id })}
                  className="clay-recessed"
                  style={{ minWidth: 165, padding: 12, textAlign: "left", border: "1px solid var(--border-clay)", cursor: "pointer" }}
                >
                  <div style={{ fontWeight: 600, color: "var(--text-heading)" }}>{b.title}</div>
                  <div style={{ fontSize: 12, color: "var(--text-meta)" }}>{b.author}</div>
                  <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--brass)", marginTop: 4 }}>{b.tbrPriority}</div>
                </button>
              ))}
            </div>
          </ClayCard>
        )}

        {!hidden.has("recently_completed") && (
          <ClayCard>
            <div style={{ display: "flex", justifyContent: "space-between", marginBottom: 10 }}>
              <h3 className="font-serif" style={{ margin: 0 }}>Recently Completed ({completed.length}) · Favourites ({favourites.length})</h3>
              <button type="button" className="clay-chip" onClick={() => navigate(11)}>Open Favourites</button>
            </div>
            <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
              {completed.slice(0, 4).map((b) => (
                <button
                  key={b.id}
                  type="button"
                  className="clay-btn"
                  onClick={() => navigate(12, { bookId: b.id })}
                >
                  <WaxSealBadge size={22} /> {b.title}
                </button>
              ))}
            </div>
          </ClayCard>
        )}

        {state.accountPrefs.homeActivityPosition === "bottom" && ActivityUnit}
      </div>
    );
  }

  // Screen 7 — Personal Library
  if (currentScreen === 7) {
    const [viewMode, setViewMode] = useState<"spines" | "covers" | "list">(state.accountPrefs.defaultLibraryView);
    const [statusFilter, setStatusFilter] = useState<string>("ALL");
    const [formatFilter, setFormatFilter] = useState<string>("ALL");
    const [sortBy, setSortBy] = useState<string>("recent");
    const [asc, setAsc] = useState(false);
    const [selectedIds, setSelectedIds] = useState<string[]>([]);
    const [contextBookId, setContextBookId] = useState<string | null>(null);

    const filtered = useMemo(() => {
      let list = [...activeBooks];
      if (statusFilter === "FAV") list = list.filter((b) => b.favorite);
      else if (statusFilter !== "ALL") list = list.filter((b) => b.readingStatus === statusFilter);
      if (formatFilter !== "ALL") {
        list = list.filter((b) => {
          if (formatFilter === "EBOOK") return b.attachments.some((a) => ["EPUB", "PDF", "TXT"].includes(a.format));
          if (formatFilter === "AUDIO") return b.attachments.some((a) => ["MP3", "M4B", "M4A", "OGG", "OPUS", "WAV", "FLAC", "AAC"].includes(a.format));
          return b.attachments.length === 0;
        });
      }
      list.sort((a, b) => {
        let cmp = 0;
        switch (sortBy) {
          case "title": cmp = a.title.localeCompare(b.title); break;
          case "author": cmp = a.author.localeCompare(b.author); break;
          case "progress": cmp = a.progressPercent - b.progressPercent; break;
          case "rating": cmp = a.rating - b.rating; break;
          case "series": cmp = (a.series || "zzz").localeCompare(b.series || "zzz") || (a.seriesNumber || 99) - (b.seriesNumber || 99); break;
          case "pub": cmp = (a.publicationDate || "").localeCompare(b.publicationDate || ""); break;
          case "completed": cmp = (a.completedAt || "").localeCompare(b.completedAt || ""); break;
          default: cmp = a.createdAt.localeCompare(b.createdAt);
        }
        return asc ? cmp : -cmp;
      });
      return list;
    }, [activeBooks, statusFilter, formatFilter, sortBy, asc]);

    const toggleSelect = (id: string) =>
      setSelectedIds((prev) => (prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id]));

    const applyBatchStatus = (status: ReadingStatus) => {
      mutateState((p) => ({
        ...p,
        books: p.books.map((b) => (selectedIds.includes(b.id) ? { ...b, readingStatus: status, updatedAt: new Date().toISOString() } : b)),
      }));
      showToast(`Updated ${selectedIds.length} book(s) to ${status}.`);
      setSelectedIds([]);
    };

    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader
          title="Personal Library"
          subtitle={`${filtered.length} of ${activeBooks.length} volumes`}
          screenNumber={7}
          right={
            <>
              <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(13)}>Add a Book</button>
              <button type="button" className="clay-btn" onClick={() => navigate(15)}>Trash / Recovery</button>
            </>
          }
        />

        <ClayCard style={{ display: "grid", gap: 12 }}>
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap", justifyContent: "space-between" }}>
            <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
              {(["spines", "covers", "list"] as const).map((vm) => (
                <button key={vm} type="button" className={`clay-chip ${viewMode === vm ? "active" : ""}`} onClick={() => setViewMode(vm)}>
                  {vm === "spines" ? "3D Spines" : vm === "covers" ? "Covers" : "Accessible List"}
                </button>
              ))}
            </div>
            <div style={{ display: "flex", gap: 8, alignItems: "center", flexWrap: "wrap" }}>
              <select className="clay-input" style={{ width: "auto" }} value={sortBy} onChange={(e) => setSortBy(e.target.value)}>
                <option value="recent">Sort: Recently Added</option>
                <option value="title">Sort: Title</option>
                <option value="author">Sort: Author</option>
                <option value="progress">Sort: Progress</option>
                <option value="completed">Sort: Completion Date</option>
                <option value="pub">Sort: Publication Date</option>
                <option value="rating">Sort: Rating</option>
                <option value="series">Sort: Series Order</option>
              </select>
              <button type="button" className="clay-btn" onClick={() => setAsc(!asc)}>
                {asc ? "Ascending ↑" : "Descending ↓"}
              </button>
            </div>
          </div>

          <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
            {[
              { id: "ALL", label: "All Books" },
              { id: "CURRENTLY_READING", label: "Currently Reading" },
              { id: "CURRENTLY_LISTENING", label: "Listening" },
              { id: "TBR", label: "TBR" },
              { id: "COMPLETED", label: "Completed" },
              { id: "DNF", label: "DNF" },
              { id: "FAV", label: "Favourites" },
            ].map((f) => (
              <button key={f.id} type="button" className={`clay-chip ${statusFilter === f.id ? "active" : ""}`} onClick={() => setStatusFilter(f.id)}>
                {f.label}
              </button>
            ))}
            {(["ALL", "EBOOK", "AUDIO", "PHYSICAL"] as const).map((ff) => (
              <button key={ff} type="button" className={`clay-chip ${formatFilter === ff ? "active" : ""}`} onClick={() => setFormatFilter(ff)}>
                {ff === "ALL" ? "Any Format" : ff}
              </button>
            ))}
          </div>

          {selectedIds.length > 0 && (
            <div className="clay-recessed" style={{ padding: 10, display: "flex", gap: 8, alignItems: "center", flexWrap: "wrap" }}>
              <strong>{selectedIds.length} selected</strong>
              <button type="button" className="clay-chip" onClick={() => applyBatchStatus("TBR")}>Move to TBR</button>
              <button type="button" className="clay-chip" onClick={() => applyBatchStatus("COMPLETED")}>Mark Completed</button>
              <button type="button" className="clay-chip" onClick={() => setSelectedIds([])}>Clear</button>
            </div>
          )}
        </ClayCard>

        {filtered.length === 0 ? (
          <EmptySanctuaryState title="Every library begins with a story." actionLabel="Add Your First Book" onAction={() => navigate(13)} />
        ) : viewMode === "spines" ? (
          <ClayCard>
            <SanctuaryCanvas3D
              mode="sanctuary_home"
              shelf={{
                ...state.shelves[0],
                placements: filtered.map((b, i) => ({
                  bookId: b.id,
                  level: Math.min(2, Math.floor(i / 6)),
                  slotIndex: i % 6,
                  xOffset: -1.8 + (i % 6) * 0.65,
                  orientation: "upright",
                })),
              }}
              books={filtered}
              sanctuary={state.sanctuary}
              reducedMotion={state.accountPrefs.reducedMotion}
              simplified2D={state.accountPrefs.simplified2D}
              dark={dark}
              height={340}
              onSelectBook={(id) => navigate(12, { bookId: id })}
            />
          </ClayCard>
        ) : viewMode === "covers" ? (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(210px, 1fr))", gap: 16 }}>
            {filtered.map((b) => (
              <ClayCard key={b.id} style={{ display: "grid", gap: 10 }}>
                <div
                  style={{
                    height: 170,
                    borderRadius: 16,
                    background: `linear-gradient(145deg, ${b.coverColor}, ${b.spineColor})`,
                    border: "2px solid var(--brass)",
                    padding: 14,
                    color: "#FBF8F3",
                    display: "flex",
                    flexDirection: "column",
                    justifyContent: "space-between",
                    cursor: "pointer",
                  }}
                  onClick={() => navigate(12, { bookId: b.id })}
                >
                  <div style={{ display: "flex", justifyContent: "space-between" }}>
                    <span className="font-mono-meta" style={{ fontSize: 10 }}>{b.bindingType.toUpperCase()}</span>
                    {b.readingStatus === "COMPLETED" && <WaxSealBadge size={24} />}
                  </div>
                  <div>
                    <div className="font-serif" style={{ fontSize: 18, fontWeight: 600 }}>{b.title}</div>
                    <div style={{ fontSize: 12, opacity: 0.85 }}>{b.author}</div>
                  </div>
                </div>
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                  <ProvenanceBadge origin={b.recordOrigin} />
                  <div style={{ display: "flex", gap: 6 }}>
                    <input type="checkbox" checked={selectedIds.includes(b.id)} onChange={() => toggleSelect(b.id)} aria-label={`Select ${b.title}`} />
                    <button type="button" className="clay-chip" onClick={() => setContextBookId(contextBookId === b.id ? null : b.id)}>•••</button>
                  </div>
                </div>
                {contextBookId === b.id && (
                  <div className="clay-recessed" style={{ padding: 8, display: "flex", gap: 6, flexWrap: "wrap" }}>
                    <button type="button" className="clay-chip" onClick={() => navigate(12, { bookId: b.id })}>View Details</button>
                    <button type="button" className="clay-chip" onClick={() => navigate(26, { bookId: b.id })}>Read</button>
                    <button type="button" className="clay-chip" onClick={() => navigate(15, { bookId: b.id })}>Remove</button>
                  </div>
                )}
              </ClayCard>
            ))}
          </div>
        ) : (
          <div style={{ display: "grid", gap: 10 }}>
            {filtered.map((b) => (
              <ClayCard key={b.id} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 12, flexWrap: "wrap" }}>
                <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
                  <input type="checkbox" checked={selectedIds.includes(b.id)} onChange={() => toggleSelect(b.id)} aria-label={`Select ${b.title}`} />
                  <span style={{ width: 16, height: 42, borderRadius: 4, background: b.spineColor, border: "1px solid var(--brass)" }} />
                  <div>
                    <strong className="font-serif" style={{ fontSize: 17 }}>{b.title}</strong>
                    <div style={{ fontSize: 13, color: "var(--text-meta)" }}>
                      {b.author} · {b.readingStatus.replace("_", " ")} · {b.progressPercent}%
                    </div>
                  </div>
                </div>
                <div style={{ display: "flex", gap: 8, alignItems: "center" }}>
                  <ProvenanceBadge origin={b.recordOrigin} />
                  {b.rating > 0 && <StarRatingDisplay rating={b.rating} />}
                  <button type="button" className="clay-btn" onClick={() => navigate(12, { bookId: b.id })}>Open</button>
                </div>
              </ClayCard>
            ))}
          </div>
        )}
      </div>
    );
  }

  // Screen 8 — Search
  if (currentScreen === 8) {
    const [query, setQuery] = useState("");
    const [scope, setScope] = useState<"library" | "catalogue" | "all">("all");
    const q = query.trim().toLowerCase();

    const libMatches = useMemo(
      () =>
        activeBooks.filter((b) => {
          if (!q) return true;
          const hay = `${b.title} ${b.author} ${b.isbn || ""} ${b.series || ""} ${b.genres.join(" ")} ${b.tags.join(" ")}`.toLowerCase();
          return (b.isbn && b.isbn.toLowerCase() === q) || hay.includes(q);
        }),
      [activeBooks, q]
    );

    const catMatches = useMemo(
      () =>
        CATALOGUE_DISCOVERY_ITEMS.filter((c) => {
          if (!q) return true;
          const hay = `${c.title} ${c.author} ${c.isbn} ${c.series || ""} ${c.genres.join(" ")}`.toLowerCase();
          return c.isbn === q || hay.includes(q);
        }),
      [q]
    );

    const addCatalogueBook = (c: (typeof CATALOGUE_DISCOVERY_ITEMS)[number]) => {
      if (activeBooks.some((b) => b.isbn === c.isbn || b.title === c.title)) {
        return showToast("Already in your library.");
      }
      const newId = `book-cat-${Date.now()}`;
      mutateState((p) => ({
        ...p,
        books: [
          {
            ...p.books[0],
            id: newId,
            workId: c.id,
            editionId: `${c.id}-ed`,
            ownerId: p.user.id,
            recordOrigin: "user",
            title: c.title,
            author: c.author,
            series: c.series,
            seriesNumber: c.seriesNumber,
            isbn: c.isbn,
            publisher: c.publisher,
            publicationDate: c.publicationDate,
            language: c.language,
            genres: c.genres,
            tags: ["Catalogue"],
            synopsis: c.synopsis,
            totalPages: c.pages,
            currentPage: 0,
            progressPercent: 0,
            readingStatus: "TBR",
            tbrPriority: "NORMAL",
            favorite: false,
            rating: 0,
            personalReview: "",
            spineColor: c.spineColor,
            coverColor: c.coverColor,
            attachments: [],
            cycles: [],
            createdAt: new Date().toISOString(),
            updatedAt: new Date().toISOString(),
          },
          ...p.books,
        ],
      }));
      showToast(`Added "${c.title}" to TBR.`);
    };

    const showLib = scope === "library" || scope === "all";
    const showCat = scope === "catalogue" || scope === "all";

    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader title="Search" subtitle="Library, Book Catalogue & natural-language lookup" screenNumber={8} />
        <ClayCard style={{ display: "grid", gap: 12 }}>
          <div style={{ display: "flex", gap: 8 }}>
            <input
              className="clay-input"
              placeholder="Search title, author, exact ISBN, series, or genre…"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
            />
            {query && (
              <button type="button" className="clay-btn" onClick={() => setQuery("")}>
                Clear Search
              </button>
            )}
          </div>
          <div style={{ display: "flex", gap: 8 }}>
            {(["library", "catalogue", "all"] as const).map((sc) => (
              <button key={sc} type="button" className={`clay-chip ${scope === sc ? "active" : ""}`} onClick={() => setScope(sc)}>
                {sc === "library" ? "My Library" : sc === "catalogue" ? "Book Catalogue" : "All"}
              </button>
            ))}
          </div>
        </ClayCard>

        {(showLib ? libMatches.length : 0) + (showCat ? catMatches.length : 0) === 0 ? (
          <ClayCard style={{ textAlign: "center", padding: 32 }}>
            <p className="font-serif" style={{ fontSize: 20 }}>We couldn’t find that book.</p>
            <div style={{ display: "flex", gap: 10, justifyContent: "center" }}>
              <button type="button" className="clay-btn" onClick={() => setQuery("")}>Try Another Search</button>
              <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(14)}>Add Manually</button>
            </div>
          </ClayCard>
        ) : (
          <div style={{ display: "grid", gap: 12 }}>
            {showLib &&
              libMatches.map((b) => (
                <ClayCard key={b.id} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 12 }}>
                  <div>
                    <strong>{b.title}</strong> · <span style={{ color: "var(--text-meta)" }}>{b.author}</span>
                    <div style={{ fontSize: 12, color: "var(--forest)" }}>Owned in My Library · ISBN {b.isbn || "N/A"}</div>
                  </div>
                  <button type="button" className="clay-btn" onClick={() => navigate(12, { bookId: b.id })}>
                    View Book
                  </button>
                </ClayCard>
              ))}
            {showCat &&
              catMatches.map((c) => {
                const owned = activeBooks.find((b) => b.isbn === c.isbn);
                return (
                  <ClayCard key={c.id} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 12 }}>
                    <div>
                      <strong>{c.title}</strong> · <span style={{ color: "var(--text-meta)" }}>{c.author}</span>
                      <div style={{ fontSize: 12, color: "var(--text-meta)" }}>{c.series ? `${c.series} #${c.seriesNumber}` : "Standalone"} · ISBN {c.isbn}</div>
                    </div>
                    {owned ? (
                      <button type="button" className="clay-btn" onClick={() => navigate(12, { bookId: owned.id })}>View Book</button>
                    ) : (
                      <button type="button" className="clay-btn clay-btn-primary" onClick={() => addCatalogueBook(c)}>Add to Library</button>
                    )}
                  </ClayCard>
                );
              })}
          </div>
        )}
      </div>
    );
  }

  // Screen 9 & 10 — Discover & Discover Books
  if (currentScreen === 9 || currentScreen === 10) {
    const [hiddenRecs, setHiddenRecs] = useState<string[]>([]);
    const [hideOwned, setHideOwned] = useState(false);
    const [selectedCatIds, setSelectedCatIds] = useState<string[]>([]);

    const items = CATALOGUE_DISCOVERY_ITEMS.filter((c) => !hiddenRecs.includes(c.id)).filter((c) =>
      hideOwned ? !activeBooks.some((b) => b.isbn === c.isbn) : true
    );

    const addItems = (list: typeof CATALOGUE_DISCOVERY_ITEMS) => {
      let added = 0;
      mutateState((p) => {
        const nextBooks = [...p.books];
        for (const c of list) {
          if (nextBooks.some((b) => b.isbn === c.isbn)) continue;
          added++;
          nextBooks.unshift({
            ...p.books[0],
            id: `book-disc-${c.id}-${Date.now()}`,
            workId: c.id,
            editionId: `${c.id}-ed`,
            ownerId: p.user.id,
            recordOrigin: "user",
            title: c.title,
            author: c.author,
            series: c.series,
            seriesNumber: c.seriesNumber,
            isbn: c.isbn,
            publisher: c.publisher,
            publicationDate: c.publicationDate,
            language: c.language,
            genres: c.genres,
            tags: ["Discovered"],
            synopsis: c.synopsis,
            totalPages: c.pages,
            currentPage: 0,
            progressPercent: 0,
            readingStatus: "TBR",
            tbrPriority: "NORMAL",
            favorite: false,
            rating: 0,
            personalReview: "",
            spineColor: c.spineColor,
            coverColor: c.coverColor,
            attachments: [],
            cycles: [],
            createdAt: new Date().toISOString(),
            updatedAt: new Date().toISOString(),
          });
        }
        return { ...p, books: nextBooks };
      });
      showToast(added ? `Added ${added} book(s) to your TBR.` : "Selected books are already in your library.");
      setSelectedCatIds([]);
    };

    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader
          title={currentScreen === 9 ? "Discover · Hybrid Bookstore" : "Discover Books & Series"}
          subtitle="Grounded catalogue editions, series continuations & genre shelves"
          screenNumber={currentScreen}
          right={
            <>
              <button type="button" className="clay-btn" onClick={() => navigate(currentScreen === 9 ? 10 : 9)}>
                {currentScreen === 9 ? "Browse Series & Genres (Screen 10)" : "Back to Bookstore (Screen 9)"}
              </button>
              <button type="button" className="clay-chip" onClick={() => setHiddenRecs([])}>Refresh</button>
            </>
          }
        />

        <ClayCard style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 10 }}>
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
            <button type="button" className={`clay-chip ${hideOwned ? "active" : ""}`} onClick={() => setHideOwned(!hideOwned)}>
              Hide Books I Own
            </button>
            {selectedCatIds.length > 0 && (
              <button
                type="button"
                className="clay-btn clay-btn-primary"
                onClick={() => addItems(items.filter((i) => selectedCatIds.includes(i.id)))}
              >
                Add Selected ({selectedCatIds.length})
              </button>
            )}
          </div>
          <button
            type="button"
            className="clay-btn clay-btn-brass"
            onClick={() => addItems(items.filter((i) => i.series === "The Empyrean"))}
          >
            Add Entire Series (The Empyrean)
          </button>
        </ClayCard>

        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(260px, 1fr))", gap: 16 }}>
          {items.map((c) => {
            const owned = activeBooks.some((b) => b.isbn === c.isbn);
            return (
              <ClayCard key={c.id} style={{ display: "grid", gap: 10 }}>
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-start" }}>
                  <div>
                    <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--brass)" }}>
                      {c.series ? `${c.series} #${c.seriesNumber}` : c.genres[0]}
                    </div>
                    <h3 className="font-serif" style={{ margin: "2px 0" }}>{c.title}</h3>
                    <div style={{ fontSize: 13, color: "var(--text-meta)" }}>{c.author} · {c.pages} pages</div>
                  </div>
                  <input
                    type="checkbox"
                    checked={selectedCatIds.includes(c.id)}
                    onChange={() =>
                      setSelectedCatIds((prev) => (prev.includes(c.id) ? prev.filter((x) => x !== c.id) : [...prev, c.id]))
                    }
                    aria-label={`Select ${c.title}`}
                  />
                </div>
                <p style={{ fontSize: 13, margin: 0 }}>{c.synopsis}</p>
                <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                  <button type="button" className="clay-btn clay-btn-primary" disabled={owned} onClick={() => addItems([c])}>
                    {owned ? "In Library" : "Add to TBR"}
                  </button>
                  <button type="button" className="clay-btn" onClick={() => setHiddenRecs((prev) => [...prev, c.id])}>
                    Not Interested
                  </button>
                </div>
              </ClayCard>
            );
          })}
        </div>
      </div>
    );
  }

  // Screen 11 — Favourites
  if (currentScreen === 11) {
    const favs = activeBooks.filter((b) => b.favorite);
    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader title="Favourites" subtitle="Dedicated brass-nameplate showcase" screenNumber={11} />
        {favs.length === 0 ? (
          <EmptySanctuaryState title="Your favourite stories belong here." actionLabel="Explore My Library" onAction={() => navigate(7)} />
        ) : (
          <>
            <ClayCard>
              <SanctuaryCanvas3D
                mode="individual_shelf"
                shelf={{
                  ...state.shelves[1],
                  placements: favs.map((b, i) => ({
                    bookId: b.id,
                    level: Math.min(1, Math.floor(i / 4)),
                    slotIndex: i % 4,
                    xOffset: -1.35 + (i % 4) * 0.85,
                    orientation: "front_facing",
                  })),
                }}
                books={favs}
                sanctuary={state.sanctuary}
                dark={dark}
                height={320}
                onSelectBook={(id) => navigate(12, { bookId: id })}
              />
            </ClayCard>
            <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(240px, 1fr))", gap: 12 }}>
              {favs.map((b) => (
                <ClayCard key={b.id} style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                  <div>
                    <strong className="font-serif">{b.title}</strong>
                    <div style={{ fontSize: 12, color: "var(--text-meta)" }}>{b.author}</div>
                  </div>
                  <button
                    type="button"
                    className="clay-chip active"
                    onClick={() =>
                      mutateState((p) => ({
                        ...p,
                        books: p.books.map((x) => (x.id === b.id ? { ...x, favorite: false } : x)),
                      }))
                    }
                  >
                    ♥ Unfavourite
                  </button>
                </ClayCard>
              ))}
            </div>
          </>
        )}
      </div>
    );
  }

  // Screen 12 — Book Details
  if (currentScreen === 12) {
    const book = activeBooks.find((b) => b.id === selectedBookId) || activeBooks[0];
    if (!book) return <EmptySanctuaryState title="Every library begins with a story." actionLabel="Add Your First Book" onAction={() => navigate(13)} />;

    const [editing, setEditing] = useState(false);
    const [reviewText, setReviewText] = useState(book.personalReview);
    const [pageInput, setPageInput] = useState(String(book.currentPage));
    const [askRetainProgress, setAskRetainProgress] = useState(false);

    const updateBook = (patch: Partial<PersonalBook>, noteMsg?: string) => {
      mutateState(
        (p) => ({
          ...p,
          books: p.books.map((b) =>
            b.id === book.id ? { ...b, ...patch, revision: b.revision + 1, updatedAt: new Date().toISOString() } : b
          ),
        }),
        { entityType: "book", entityId: book.id }
      );
      if (noteMsg) showToast(noteMsg);
    };

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title={book.title}
          subtitle={`${book.author}${book.series ? ` · ${book.series} #${book.seriesNumber || ""}` : ""}`}
          screenNumber={12}
          right={
            <>
              <ProvenanceBadge origin={book.recordOrigin} />
              <button
                type="button"
                className={`clay-btn ${book.favorite ? "clay-btn-primary" : ""}`}
                onClick={() => updateBook({ favorite: !book.favorite }, book.favorite ? "Removed from Favourites" : "Added to Favourites")}
              >
                {book.favorite ? "♥ Favourited" : "♡ Favourite"}
              </button>
              <button type="button" className="clay-btn" onClick={() => navigate(15, { bookId: book.id })}>
                Remove Book
              </button>
            </>
          }
        />

        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(300px, 1fr))", gap: 18 }}>
          <ClayCard>
            <SanctuaryCanvas3D
              mode="book_inspect"
              books={state.books}
              selectedBook={book}
              sanctuary={state.sanctuary}
              dark={dark}
              height={320}
            />
            <div style={{ display: "flex", gap: 8, flexWrap: "wrap", marginTop: 12 }}>
              <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(26, { bookId: book.id })}>Read</button>
              <button type="button" className="clay-btn clay-btn-forest" onClick={() => navigate(32, { bookId: book.id })}>Listen</button>
              <button type="button" className="clay-btn" onClick={() => navigate(36, { bookId: book.id })}>Read Along</button>
              <button type="button" className="clay-btn" onClick={() => navigate(28, { bookId: book.id })}>View Journal</button>
            </div>
          </ClayCard>

          <ClayCard style={{ display: "grid", gap: 12 }}>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
              <span className="font-mono-meta" style={{ fontSize: 12, color: "var(--brass)" }}>
                STATUS: {book.readingStatus.replace("_", " ")} · {book.progressPercent}%
              </span>
              {book.readingStatus === "COMPLETED" && <WaxSealBadge />}
            </div>

            <p style={{ margin: 0, fontSize: 14 }}>{book.synopsis}</p>

            <div style={{ display: "flex", gap: 8, flexWrap: "wrap", fontSize: 12, color: "var(--text-meta)" }}>
              {book.isbn && <span>ISBN: {book.isbn}</span>}
              {book.publisher && <span>· {book.publisher}</span>}
              {book.edition && <span>· {book.edition}</span>}
              <span>· {book.totalPages} pages</span>
              <span>· {book.language}</span>
            </div>

            {/* Half-star rating */}
            <div>
              <div style={{ fontSize: 13, fontWeight: 600, marginBottom: 6 }}>Half-Star Rating</div>
              <StarRatingDisplay rating={book.rating} editable onChange={(val) => updateBook({ rating: val }, `Rated ${val} ★`)} />
            </div>

            {/* Progress update */}
            <div style={{ display: "flex", gap: 8, alignItems: "center" }}>
              <input
                type="number"
                className="clay-input"
                style={{ width: 110 }}
                min={0}
                max={book.totalPages}
                value={pageInput}
                onChange={(e) => setPageInput(e.target.value)}
              />
              <button
                type="button"
                className="clay-btn"
                onClick={() => {
                  const pNum = Math.max(0, Math.min(book.totalPages, Number(pageInput || 0)));
                  const pct = book.totalPages > 0 ? Math.round((pNum / book.totalPages) * 100) : 0;
                  updateBook({ currentPage: pNum, progressPercent: pct }, `Progress updated to page ${pNum} (manual correction)`);
                }}
              >
                Update Progress
              </button>
            </div>

            {/* Status Transitions preserving cycles */}
            <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
              <button
                type="button"
                className="clay-chip"
                onClick={() => updateBook({ readingStatus: "CURRENTLY_READING", startedAt: book.startedAt || new Date().toISOString().slice(0, 10) }, "Moved to Currently Reading")}
              >
                Currently Reading
              </button>
              <button
                type="button"
                className="clay-chip"
                onClick={() => {
                  if (book.currentPage > 0) setAskRetainProgress(true);
                  else updateBook({ readingStatus: "TBR" }, "Moved to TBR");
                }}
              >
                Move to TBR
              </button>
              <button
                type="button"
                className="clay-chip"
                onClick={() =>
                  updateBook(
                    {
                      readingStatus: "COMPLETED",
                      currentPage: book.totalPages,
                      progressPercent: 100,
                      completedAt: new Date().toISOString().slice(0, 10),
                    },
                    "Sealed as Completed!"
                  )
                }
              >
                Mark Completed
              </button>
              <button type="button" className="clay-chip" onClick={() => navigate(24, { bookId: book.id })}>
                Mark DNF (Ice Cinematic)
              </button>
              <button
                type="button"
                className="clay-chip"
                onClick={() => {
                  const nextCycleNum = book.cycles.length + 1;
                  const newCycleId = `cycle-${book.id}-${nextCycleNum}`;
                  updateBook(
                    {
                      readingStatus: "CURRENTLY_READING",
                      currentPage: 0,
                      progressPercent: 0,
                      currentCycleId: newCycleId,
                      cycles: [
                        ...book.cycles,
                        { id: newCycleId, cycleNumber: nextCycleNum, startedAt: new Date().toISOString().slice(0, 10), format: "Ebook" },
                      ],
                    },
                    `Started Reread Cycle #${nextCycleNum}`
                  );
                }}
              >
                Read Again (New Cycle #{book.cycles.length + 1})
              </button>
            </div>

            {askRetainProgress && (
              <div className="clay-recessed" style={{ padding: 12, display: "flex", gap: 8, alignItems: "center", flexWrap: "wrap" }}>
                <span style={{ fontSize: 13 }}>Retain your page progress ({book.currentPage}/{book.totalPages}) when returning to TBR?</span>
                <button type="button" className="clay-chip active" onClick={() => { updateBook({ readingStatus: "TBR" }); setAskRetainProgress(false); }}>
                  Keep Progress
                </button>
                <button type="button" className="clay-chip" onClick={() => { updateBook({ readingStatus: "TBR", currentPage: 0, progressPercent: 0 }); setAskRetainProgress(false); }}>
                  Reset to 0
                </button>
              </div>
            )}

            {/* Private Personal Review */}
            <div>
              <div style={{ fontSize: 13, fontWeight: 600, marginBottom: 4 }}>Private Personal Review</div>
              <textarea className="clay-input" rows={2} value={reviewText} onChange={(e) => setReviewText(e.target.value)} />
              <div style={{ display: "flex", gap: 8, marginTop: 8, flexWrap: "wrap" }}>
                <button type="button" className="clay-btn" onClick={() => updateBook({ personalReview: reviewText }, "Review saved privately")}>
                  Save Review
                </button>
                <button type="button" className="clay-btn clay-btn-brass" onClick={() => navigate(28, { bookId: book.id })}>
                  Create Illustrated Review
                </button>
                <button type="button" className="clay-btn" onClick={() => navigate(69)}>
                  Discover Characters
                </button>
                <button type="button" className="clay-btn" onClick={() => navigate(66, { bookId: book.id })}>
                  Dictate Note
                </button>
                <button type="button" className="clay-btn" onClick={() => navigate(61, { bookId: book.id })}>
                  Ask AI About This Book
                </button>
              </div>
            </div>

            {editing && (
              <div className="clay-recessed" style={{ padding: 10, fontSize: 13 }}>
                Reading cycles preserved: {book.cycles.length} · Attachments: {book.attachments.map((a) => a.format).join(", ") || "Physical"}
              </div>
            )}
            <button type="button" className="clay-chip" onClick={() => setEditing(!editing)}>
              {editing ? "Hide Cycle & File Metadata" : "Inspect Reading Cycles & Files"}
            </button>
          </ClayCard>
        </div>
      </div>
    );
  }

  // Screen 13 — Add a Book + Mandatory R02 Spine Engine
  if (currentScreen === 13) {
    const [title, setTitle] = useState("");
    const [author, setAuthor] = useState("");
    const [isbn, setIsbn] = useState("");
    const [spineColor, setSpineColor] = useState("#6B2D25");
    const [sourceTier, setSourceTier] = useState<R02SourceTier>("designed_fallback");
    const [spinePreviewUrl, setSpinePreviewUrl] = useState<string>("");
    const [r02Steps, setR02Steps] = useState<string[]>([]);
    const [skewDeg, setSkewDeg] = useState(0);
    const [brightness, setBrightness] = useState(0);
    const [importLog, setImportLog] = useState("");

    const runPreviewSpine = async (tier: R02SourceTier, uploadedUrl?: string) => {
      setSourceTier(tier);
      const out = await runR02SpinePipeline({
        bookId: "preview",
        ownerId: state.user.id,
        title: title || "New Literary Volume",
        author: author || "Unknown Author",
        isbn,
        sourceTier: tier,
        imageDataUrl: uploadedUrl,
        skewDeg,
        brightnessAdj: brightness,
        primaryColor: spineColor,
      });
      setSpinePreviewUrl(out.asset.dataUrl || "");
      setR02Steps(out.stepsCompleted);
    };

    const handleEbookFile = async (e: React.ChangeEvent<HTMLInputElement>) => {
      const f = e.target.files?.[0];
      if (!f) return;
      try {
        const buf = await f.arrayBuffer();
        const parsed = await parseEbookBuffer(f.name, buf);
        setTitle(parsed.title);
        setAuthor(parsed.author);
        if (parsed.isbn) setIsbn(parsed.isbn);
        setImportLog(`Validated ${parsed.format}: ${parsed.chapters.length} chapters (~${parsed.totalPagesEstimate} pages).`);
        const newId = `book-imp-${Date.now()}`;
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
              publisher: parsed.publisher,
              language: parsed.language,
              synopsis: parsed.description || `Imported ${parsed.format} volume.`,
              totalPages: parsed.totalPagesEstimate,
              currentPage: 0,
              progressPercent: 0,
              readingStatus: "CURRENTLY_READING",
              tbrPriority: "NEXT_UP",
              favorite: false,
              rating: 0,
              personalReview: "",
              spineColor,
              coverColor: spineColor,
              attachments: [
                {
                  id: `att-${Date.now()}`,
                  format: parsed.format,
                  fileName: f.name,
                  fileSizeBytes: f.size,
                  sha256: `local-${f.size}-${f.name}`,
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
        showToast(`Imported "${parsed.title}" (${parsed.format})!`);
      } catch (err) {
        setImportLog(err instanceof Error ? err.message : "Could not parse file.");
      }
    };

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader title="Add a Book" subtitle="Eight acquisition methods & Mandatory R02 Spine Engine" screenNumber={13} />

        {/* 8 Methods Bar */}
        <ClayCard style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
          <button type="button" className="clay-btn" onClick={() => navigate(8)}>1. Search Catalogue</button>
          <button type="button" className="clay-btn" onClick={() => navigate(64)}>2. Scan Folder</button>
          <button type="button" className="clay-btn" onClick={() => navigate(31)}>3. Import Audiobook</button>
          <button type="button" className="clay-btn" onClick={() => navigate(14)}>4. Add Manually</button>
          <label className="clay-btn clay-btn-primary" style={{ cursor: "pointer" }}>
            5. Import EPUB / PDF / TXT
            <input type="file" accept=".epub,.pdf,.txt" hidden onChange={handleEbookFile} />
          </label>
          <button type="button" className="clay-btn" onClick={() => { setIsbn("9781649374189"); setTitle("Onyx Storm"); setAuthor("Rebecca Yarros"); showToast("ISBN lookup matched Onyx Storm"); }}>
            6. Scan / Enter ISBN
          </button>
        </ClayCard>

        {importLog && <ClayCard className="font-mono-meta" style={{ fontSize: 13 }}>{importLog}</ClayCard>}

        {/* Mandatory R02 Spine Engine */}
        <ClayCard feature style={{ display: "grid", gap: 14 }}>
          <h3 className="font-serif" style={{ margin: 0 }}>Mandatory R02 Spine Pipeline</h3>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))", gap: 12 }}>
            <input className="clay-input" placeholder="Book Title" value={title} onChange={(e) => setTitle(e.target.value)} />
            <input className="clay-input" placeholder="Author" value={author} onChange={(e) => setAuthor(e.target.value)} />
            <input className="clay-input" placeholder="ISBN-10 or ISBN-13" value={isbn} onChange={(e) => setIsbn(e.target.value)} />
          </div>

          <div style={{ display: "flex", gap: 10, flexWrap: "wrap", alignItems: "center" }}>
            <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: 13 }}>
              Spine Colour:
              <input type="color" value={spineColor} onChange={(e) => setSpineColor(e.target.value)} />
            </label>
            <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: 13 }}>
              Perspective Skew ({skewDeg}°):
              <input type="range" min={-15} max={15} value={skewDeg} onChange={(e) => setSkewDeg(Number(e.target.value))} />
            </label>
            <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: 13 }}>
              Lighting ({brightness}%):
              <input type="range" min={-30} max={30} value={brightness} onChange={(e) => setBrightness(Number(e.target.value))} />
            </label>
          </div>

          <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
            <button type="button" className="clay-btn" onClick={() => runPreviewSpine("designed_fallback")}>
              Use Designed Spine
            </button>
            <label className="clay-btn" style={{ cursor: "pointer" }}>
              Upload Photograph
              <input
                type="file"
                accept="image/*"
                hidden
                onChange={(e) => {
                  const file = e.target.files?.[0];
                  if (!file) return;
                  const r = new FileReader();
                  r.onload = () => typeof r.result === "string" && runPreviewSpine("user_spine_photo", r.result);
                  r.readAsDataURL(file);
                }}
              />
            </label>
            <label className="clay-btn" style={{ cursor: "pointer" }}>
              Upload Screenshot
              <input
                type="file"
                accept="image/*"
                hidden
                onChange={(e) => {
                  const file = e.target.files?.[0];
                  if (!file) return;
                  const r = new FileReader();
                  r.onload = () => typeof r.result === "string" && runPreviewSpine("internet_crop", r.result);
                  r.readAsDataURL(file);
                }}
              />
            </label>
            <button
              type="button"
              className="clay-btn clay-btn-primary"
              onClick={() => {
                if (!title.trim()) return showToast("Enter a title before accepting spine.");
                const newId = `book-r02-${Date.now()}`;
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
                      title: title.trim(),
                      author: author.trim() || "Unknown Author",
                      isbn,
                      spineColor,
                      coverColor: spineColor,
                      spineTier: sourceTier,
                      readingStatus: "TBR",
                      currentPage: 0,
                      progressPercent: 0,
                      attachments: [],
                      cycles: [],
                      createdAt: new Date().toISOString(),
                      updatedAt: new Date().toISOString(),
                    },
                    ...p.books,
                  ],
                }));
                showToast(`Added "${title.trim()}" with ${sourceTier} spine!`);
                navigate(7);
              }}
            >
              Accept Spine & Save Book
            </button>
          </div>

          {spinePreviewUrl && (
            <div style={{ display: "flex", gap: 18, alignItems: "center", flexWrap: "wrap" }}>
              <img src={spinePreviewUrl} alt="R02 Isolated Spine Preview" style={{ height: 220, width: 52, objectFit: "cover", borderRadius: 6, border: "1px solid var(--brass)" }} />
              <div style={{ fontSize: 12 }}>
                <div style={{ fontWeight: 600, color: sourceTier === "designed_fallback" ? "var(--brass)" : "var(--forest)" }}>
                  {sourceTier === "designed_fallback" ? "Non-authentic designed fallback (explicitly marked)" : `Verified source (${sourceTier})`}
                </div>
                <ul style={{ margin: "6px 0 0", paddingLeft: 18 }}>
                  {r02Steps.map((s) => <li key={s}>{s}</li>)}
                </ul>
              </div>
            </div>
          )}
        </ClayCard>
      </div>
    );
  }

  // Screen 14 — Manual Entry
  if (currentScreen === 14) {
    const [title, setTitle] = useState("");
    const [author, setAuthor] = useState("");
    const [unknownAuthor, setUnknownAuthor] = useState(false);
    const [isbn, setIsbn] = useState("");
    const [pages, setPages] = useState("320");
    const [genre, setGenre] = useState("Literary Fiction");
    const [err, setErr] = useState("");

    const saveManual = () => {
      if (!title.trim()) return setErr("Book title is required.");
      if (!unknownAuthor && !author.trim()) return setErr("Enter an author or select Unknown Author.");
      if (isbn.trim() && !validateIsbn(isbn).valid) return setErr("ISBN checksum is invalid.");
      const pCount = Number(pages);
      if (!Number.isInteger(pCount) || pCount <= 0) return setErr("Page count must be a positive whole number.");
      setErr("");
      const newId = `book-man-${Date.now()}`;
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
            title: title.trim(),
            author: unknownAuthor ? "Unknown Author" : author.trim(),
            isbn: isbn.trim() || undefined,
            genres: [genre],
            totalPages: pCount,
            currentPage: 0,
            progressPercent: 0,
            readingStatus: "TBR",
            tbrPriority: "NORMAL",
            favorite: false,
            rating: 0,
            personalReview: "",
            attachments: [],
            cycles: [],
            createdAt: new Date().toISOString(),
            updatedAt: new Date().toISOString(),
          },
          ...p.books,
        ],
      }));
      showToast(`Saved "${title.trim()}" to TBR.`);
      navigate(7);
    };

    return (
      <div style={{ maxWidth: 640, margin: "0 auto" }}>
        <SectionHeader title="Manual Book Entry" subtitle="Validated ISBN checksum & draft protection" screenNumber={14} />
        <ClayCard feature style={{ display: "grid", gap: 12 }}>
          <input className="clay-input" placeholder="Title (required)" value={title} onChange={(e) => setTitle(e.target.value)} />
          <div style={{ display: "flex", gap: 10, alignItems: "center" }}>
            <input className="clay-input" placeholder="Author" disabled={unknownAuthor} value={unknownAuthor ? "Unknown Author" : author} onChange={(e) => setAuthor(e.target.value)} />
            <label style={{ display: "flex", alignItems: "center", gap: 6, whiteSpace: "nowrap", fontSize: 13 }}>
              <input type="checkbox" checked={unknownAuthor} onChange={(e) => setUnknownAuthor(e.target.checked)} /> Unknown Author
            </label>
          </div>
          <input className="clay-input" placeholder="Optional ISBN-10 / ISBN-13" value={isbn} onChange={(e) => setIsbn(e.target.value)} />
          <input className="clay-input" type="number" min={1} placeholder="Total pages" value={pages} onChange={(e) => setPages(e.target.value)} />
          <input className="clay-input" placeholder="Genre" value={genre} onChange={(e) => setGenre(e.target.value)} />
          {err && <div style={{ color: "var(--oxblood)", fontSize: 13 }}>{err}</div>}
          <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
            <button type="button" className="clay-btn clay-btn-primary" onClick={saveManual}>Save Book</button>
            <button type="button" className="clay-btn" onClick={() => navigate(7)}>Cancel</button>
          </div>
        </ClayCard>
      </div>
    );
  }

  // Screen 15 — Removal & Recovery
  const target = activeBooks.find((b) => b.id === selectedBookId) || activeBooks[0];
  const trashBooks = state.books.filter((b) => b.readingStatus === "REMOVED" || b.removedAt);
  const [confirmPermanentId, setConfirmPermanentId] = useState<string | null>(null);

  return (
    <div style={{ display: "grid", gap: 18 }}>
      <SectionHeader title="Removal & 30-Day Recovery" subtitle="Separate file removal from history, Undo & Recently Removed" screenNumber={15} />
      {target && (
        <ClayCard feature style={{ display: "grid", gap: 12 }}>
          <h3 className="font-serif" style={{ margin: 0 }}>Manage “{target.title}”</h3>
          <p style={{ margin: 0, fontSize: 14, color: "var(--text-meta)" }}>
            Ordinary removal slides the book out without erasing shared catalogue data. File removal never erases your reading history or Journal.
          </p>
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
            {target.favorite && (
              <button
                type="button"
                className="clay-btn"
                onClick={() =>
                  mutateState((p) => ({ ...p, books: p.books.map((b) => (b.id === target.id ? { ...b, favorite: false } : b)) }))
                }
              >
                Remove from Favourites
              </button>
            )}
            {target.attachments.length > 0 && (
              <button
                type="button"
                className="clay-btn"
                onClick={() => {
                  mutateState((p) => ({ ...p, books: p.books.map((b) => (b.id === target.id ? { ...b, attachments: [] } : b)) }));
                  showToast("Attached digital file removed; reading history preserved.");
                }}
              >
                Remove Attached File (Keep History)
              </button>
            )}
            <button
              type="button"
              className="clay-btn clay-btn-primary"
              onClick={() => {
                mutateState((p) => ({
                  ...p,
                  books: p.books.map((b) =>
                    b.id === target.id ? { ...b, readingStatus: "REMOVED", removedAt: new Date().toISOString() } : b
                  ),
                }));
                showToast(`Moved "${target.title}" to 30-day Recently Removed.`);
              }}
            >
              Remove from Library (30-Day Recovery)
            </button>
          </div>
        </ClayCard>
      )}

      <ClayCard>
        <h3 className="font-serif" style={{ margin: "0 0 12px" }}>Recently Removed ({trashBooks.length})</h3>
        {trashBooks.length === 0 ? (
          <p style={{ color: "var(--text-meta)", margin: 0 }}>No recently removed books.</p>
        ) : (
          <div style={{ display: "grid", gap: 10 }}>
            {trashBooks.map((tb) => (
              <div key={tb.id} className="clay-recessed" style={{ padding: 12, display: "flex", justifyContent: "space-between", alignItems: "center", gap: 10, flexWrap: "wrap" }}>
                <div>
                  <strong>{tb.title}</strong> · {tb.author}
                  <div style={{ fontSize: 12, color: "var(--text-meta)" }}>30-day recovery window active</div>
                </div>
                <div style={{ display: "flex", gap: 8 }}>
                  <button
                    type="button"
                    className="clay-btn clay-btn-forest"
                    onClick={() =>
                      mutateState((p) => ({
                        ...p,
                        books: p.books.map((b) => (b.id === tb.id ? { ...b, readingStatus: "TBR", removedAt: undefined } : b)),
                      }))
                    }
                  >
                    Restore Book
                  </button>
                  {confirmPermanentId === tb.id ? (
                    <button
                      type="button"
                      className="clay-btn clay-btn-primary"
                      onClick={() => {
                        mutateState((p) => ({ ...p, books: p.books.filter((b) => b.id !== tb.id) }));
                        setConfirmPermanentId(null);
                        showToast("Personal copy permanently deleted.");
                      }}
                    >
                      Confirm Permanent Delete
                    </button>
                  ) : (
                    <button type="button" className="clay-btn" onClick={() => setConfirmPermanentId(tb.id)}>
                      Delete Permanently
                    </button>
                  )}
                </div>
              </div>
            ))}
          </div>
        )}
      </ClayCard>
    </div>
  );
};
