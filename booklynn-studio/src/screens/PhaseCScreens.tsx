import React, { useEffect, useMemo, useState } from "react";
import {
  ClayCard,
  EmptySanctuaryState,
  SectionHeader,
  StarRatingDisplay,
  WaxSealBadge,
} from "../components/ClayUI";
import {
  evaluateSmartShelf,
  layoutShelfPlacements,
  type ShelfSortKey,
  validateShelfPlacement,
} from "../core/bookshelfEngine";
import type {
  BookOrientation,
  BookshelfRecord,
  DecorationPlacement,
  FigurineConfig,
  FigurinePose,
  FigurineStyle,
  ShelfMaterialId,
  ShelfStyleId,
  SmartShelfRule,
} from "../models/types";
import { useBooklynn } from "../state/BooklynnContext";
import { SanctuaryCanvas3D } from "../three/SanctuaryCanvas3D";

const SHELF_STYLES: ShelfStyleId[] = [
  "Floating",
  "Classic Freestanding",
  "Tall Library",
  "Cubby",
  "Arched",
  "Glass Cabinet",
  "Open Minimalist",
  "Mantel",
];

const SHELF_MATERIALS: ShelfMaterialId[] = [
  "Walnut",
  "Mahogany",
  "Honey Oak",
  "Espresso",
  "Aged Ivory",
  "Cherry",
];

const FIGURINE_STYLES: FigurineStyle[] = [
  "Realistic painted collectible",
  "Chibi",
  "Bronze",
  "Marble",
  "Ceramic",
  "Action figure",
  "Fantasy sculpture",
];

const FIGURINE_POSES: FigurinePose[] = [
  "Standing",
  "Sitting",
  "Shelf-edge sitting (both legs)",
  "Shelf-edge sitting (one leg)",
  "Cross-legged",
  "One knee raised",
  "Leaning",
  "Reclining",
  "Kneeling",
  "Reading",
  "Holding accessory",
  "Creature perching",
  "Creature sleeping",
];

export const PhaseCScreens: React.FC = () => {
  const {
    currentScreen,
    state,
    selectedBookId,
    selectedShelfId,
    navigate,
    mutateState,
    dark,
    showToast,
  } = useBooklynn();

  const activeBooks = useMemo(
    () => state.books.filter((b) => b.readingStatus !== "REMOVED" && !b.removedAt),
    [state.books]
  );

  // Screen 16 — Bookshelves Overview
  if (currentScreen === 16) {
    const visibleShelves = state.shelves.filter((s) => !s.hidden).sort((a, b) => a.orderIndex - b.orderIndex);
    const hiddenShelves = state.shelves.filter((s) => s.hidden);

    const systemCounts = [
      { label: "Currently Reading", screen: 20, count: activeBooks.filter((b) => b.readingStatus === "CURRENTLY_READING" || b.readingStatus === "CURRENTLY_LISTENING").length },
      { label: "TBR Queue", screen: 21, count: activeBooks.filter((b) => b.readingStatus === "TBR").length },
      { label: "Completed", screen: 22, count: activeBooks.filter((b) => b.readingStatus === "COMPLETED").length },
      { label: "Unfinished (DNF)", screen: 23, count: activeBooks.filter((b) => b.readingStatus === "DNF").length },
      { label: "Favourites", screen: 11, count: activeBooks.filter((b) => b.favorite).length },
    ];

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Bookshelves & Collections"
          subtitle="Genuine 3D shelves & automatic reading collections"
          screenNumber={16}
          right={
            <>
              <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(17)}>
                Create Shelf (Studio)
              </button>
              <button type="button" className="clay-btn" onClick={() => navigate(19)}>
                Figurines & Decor
              </button>
            </>
          }
        />

        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(175px, 1fr))", gap: 12 }}>
          {systemCounts.map((c) => (
            <ClayCard key={c.label} style={{ cursor: "pointer" }}>
              <button
                type="button"
                onClick={() => navigate(c.screen)}
                style={{ background: "none", border: "none", width: "100%", textAlign: "left", cursor: "pointer", padding: 0, color: "inherit" }}
              >
                <div className="font-mono-meta" style={{ fontSize: 26, fontWeight: 600, color: "var(--oxblood)" }}>{c.count}</div>
                <div className="font-serif" style={{ fontSize: 17 }}>{c.label}</div>
              </button>
            </ClayCard>
          ))}
        </div>

        <div style={{ display: "grid", gap: 16 }}>
          {visibleShelves.map((shelf) => {
            const shelfBooks = shelf.isSmart ? evaluateSmartShelf(activeBooks, shelf) : activeBooks;
            return (
              <ClayCard key={shelf.id} feature style={{ display: "grid", gap: 12 }}>
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 10 }}>
                  <div>
                    <h2 className="font-serif" style={{ margin: 0 }}>{shelf.name}</h2>
                    <div style={{ fontSize: 13, color: "var(--text-meta)" }}>
                      {shelf.style} · {shelf.material} · {shelf.levels} levels · {shelf.isSmart ? shelfBooks.length : shelf.placements.length} books
                    </div>
                  </div>
                  <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                    <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(18, { shelfId: shelf.id })}>
                      Open Shelf
                    </button>
                    <button type="button" className="clay-btn" onClick={() => navigate(17, { shelfId: shelf.id })}>
                      Edit Construction
                    </button>
                    <button
                      type="button"
                      className="clay-btn"
                      onClick={() => {
                        const copyId = `shelf-copy-${Date.now()}`;
                        mutateState((p) => ({
                          ...p,
                          shelves: [
                            ...p.shelves,
                            { ...shelf, id: copyId, isSystemCollection: false, name: `${shelf.name} (Copy)`, orderIndex: p.shelves.length },
                          ],
                        }));
                        showToast(`Duplicated "${shelf.name}"`);
                      }}
                    >
                      Duplicate
                    </button>
                    {!shelf.isSystemCollection && (
                      <button
                        type="button"
                        className="clay-btn"
                        onClick={() => {
                          mutateState((p) => ({
                            ...p,
                            shelves: p.shelves.filter((s) => s.id !== shelf.id),
                          }));
                          showToast(`Deleted shelf "${shelf.name}". Books remain in your library.`);
                        }}
                      >
                        Delete Shelf
                      </button>
                    )}
                    <button
                      type="button"
                      className="clay-chip"
                      onClick={() => mutateState((p) => ({ ...p, shelves: p.shelves.map((s) => (s.id === shelf.id ? { ...s, hidden: true } : s)) }))}
                    >
                      Hide
                    </button>
                  </div>
                </div>
                <SanctuaryCanvas3D
                  mode="sanctuary_home"
                  shelf={shelf}
                  books={activeBooks}
                  sanctuary={state.sanctuary}
                  dark={dark}
                  height={240}
                  onSelectBook={(id) => navigate(12, { bookId: id })}
                />
              </ClayCard>
            );
          })}
        </div>

        {hiddenShelves.length > 0 && (
          <ClayCard>
            <div style={{ fontWeight: 600, marginBottom: 8 }}>Hidden Shelves ({hiddenShelves.length})</div>
            <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
              {hiddenShelves.map((hs) => (
                <button
                  key={hs.id}
                  type="button"
                  className="clay-btn"
                  onClick={() => mutateState((p) => ({ ...p, shelves: p.shelves.map((s) => (s.id === hs.id ? { ...s, hidden: false } : s)) }))}
                >
                  Restore “{hs.name}”
                </button>
              ))}
            </div>
          </ClayCard>
        )}
      </div>
    );
  }

  // Screen 17 — Bookshelf Construction Studio
  if (currentScreen === 17) {
    const existing = state.shelves.find((s) => s.id === selectedShelfId);
    const [draft, setDraft] = useState<BookshelfRecord>(() =>
      existing
        ? { ...existing }
        : {
            id: `shelf-${Date.now()}`,
            ownerId: state.user.id,
            recordOrigin: "user",
            name: "New Custom Shelf",
            isSystemCollection: false,
            hidden: false,
            orderIndex: state.shelves.length,
            style: "Classic Freestanding",
            material: "Walnut",
            widthUnits: 4.8,
            heightUnits: 3.8,
            depthUnits: 0.72,
            levels: 3,
            boardThickness: 0.085,
            hasBackPanel: true,
            integratedLight: true,
            glassDoorsOpen: true,
            nameplateStyle: "brass",
            isSmart: false,
            smartCombinator: "AND",
            smartRules: [],
            placements: activeBooks.slice(0, 6).map((b, i) => ({
              bookId: b.id,
              level: i % 3,
              slotIndex: i,
              xOffset: -1.4 + (i % 2) * 0.6,
              orientation: "upright",
            })),
            originalPlacements: [],
            decorations: [],
            figurines: [],
            revision: 1,
            updatedAt: new Date().toISOString(),
          }
    );
    const [ruleField, setRuleField] = useState<SmartShelfRule["field"]>("genre");
    const [ruleValue, setRuleValue] = useState("Fantasy");

    const smartPreviewBooks = useMemo(
      () => (draft.isSmart ? evaluateSmartShelf(activeBooks, draft) : []),
      [activeBooks, draft]
    );

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Bookshelf Construction Studio"
          subtitle="Genuine 3D geometry, materials, doors & smart collection rules"
          screenNumber={17}
          right={
            <button
              type="button"
              className="clay-btn clay-btn-primary"
              onClick={() => {
                mutateState((p) => {
                  const exists = p.shelves.some((s) => s.id === draft.id);
                  const next = exists
                    ? p.shelves.map((s) => (s.id === draft.id ? { ...draft, revision: s.revision + 1 } : s))
                    : [...p.shelves, draft];
                  return { ...p, shelves: next };
                });
                showToast(`Saved "${draft.name}".`);
                navigate(18, { shelfId: draft.id });
              }}
            >
              Save Shelf
            </button>
          }
        />

        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(310px, 1fr))", gap: 18 }}>
          <ClayCard>
            <SanctuaryCanvas3D
              mode="individual_shelf"
              shelf={draft}
              books={activeBooks}
              sanctuary={state.sanctuary}
              dark={dark}
              height={360}
            />
          </ClayCard>

          <ClayCard style={{ display: "grid", gap: 12 }}>
            <input className="clay-input" value={draft.name} onChange={(e) => setDraft({ ...draft, name: e.target.value })} placeholder="Shelf Name" />

            <div>
              <div style={{ fontSize: 12, fontWeight: 600, marginBottom: 6 }}>Style</div>
              <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
                {SHELF_STYLES.map((st) => (
                  <button key={st} type="button" className={`clay-chip ${draft.style === st ? "active" : ""}`} onClick={() => setDraft({ ...draft, style: st })}>
                    {st}
                  </button>
                ))}
              </div>
            </div>

            <div>
              <div style={{ fontSize: 12, fontWeight: 600, marginBottom: 6 }}>Wood / Material</div>
              <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
                {SHELF_MATERIALS.map((mat) => (
                  <button key={mat} type="button" className={`clay-chip ${draft.material === mat ? "active" : ""}`} onClick={() => setDraft({ ...draft, material: mat })}>
                    {mat}
                  </button>
                ))}
              </div>
            </div>

            <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 10 }}>
              <label style={{ fontSize: 12 }}>
                Width ({draft.widthUnits.toFixed(1)})
                <input type="range" min={2.8} max={7.2} step={0.2} value={draft.widthUnits} onChange={(e) => setDraft({ ...draft, widthUnits: Number(e.target.value) })} style={{ width: "100%" }} />
              </label>
              <label style={{ fontSize: 12 }}>
                Levels ({draft.levels})
                <input type="range" min={1} max={5} step={1} value={draft.levels} onChange={(e) => setDraft({ ...draft, levels: Number(e.target.value) })} style={{ width: "100%" }} />
              </label>
            </div>

            <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
              <button type="button" className={`clay-chip ${draft.hasBackPanel ? "active" : ""}`} onClick={() => setDraft({ ...draft, hasBackPanel: !draft.hasBackPanel })}>
                Back Panel
              </button>
              <button type="button" className={`clay-chip ${draft.integratedLight ? "active" : ""}`} onClick={() => setDraft({ ...draft, integratedLight: !draft.integratedLight })}>
                Integrated Light
              </button>
              {draft.style === "Glass Cabinet" && (
                <button type="button" className={`clay-chip ${draft.glassDoorsOpen ? "active" : ""}`} onClick={() => setDraft({ ...draft, glassDoorsOpen: !draft.glassDoorsOpen })}>
                  {draft.glassDoorsOpen ? "Close Glass Doors" : "Open Glass Doors"}
                </button>
              )}
              <button type="button" className={`clay-chip ${draft.isSmart ? "active" : ""}`} onClick={() => setDraft({ ...draft, isSmart: !draft.isSmart })}>
                Smart Collection Rules
              </button>
            </div>

            {draft.isSmart && (
              <div className="clay-recessed" style={{ padding: 12, display: "grid", gap: 8 }}>
                <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
                  <select className="clay-input" style={{ width: "auto" }} value={ruleField} onChange={(e) => setRuleField(e.target.value as SmartShelfRule["field"])}>
                    <option value="genre">Genre</option>
                    <option value="author">Author</option>
                    <option value="series">Series</option>
                    <option value="status">Status</option>
                    <option value="rating">Min Rating</option>
                    <option value="tag">Tag</option>
                  </select>
                  <input className="clay-input" style={{ flex: 1 }} value={ruleValue} onChange={(e) => setRuleValue(e.target.value)} />
                  <button
                    type="button"
                    className="clay-btn"
                    onClick={() =>
                      setDraft({
                        ...draft,
                        smartRules: [...draft.smartRules, { field: ruleField, operator: ruleField === "rating" ? "gte" : "contains", value: ruleValue }],
                      })
                    }
                  >
                    Add Rule
                  </button>
                </div>
                <div style={{ fontSize: 12 }}>
                  Combinator:{" "}
                  <button
                    type="button"
                    className="clay-chip active"
                    onClick={() => setDraft({ ...draft, smartCombinator: draft.smartCombinator === "AND" ? "OR" : "AND" })}
                  >
                    {draft.smartCombinator}
                  </button>{" "}
                  · Matches {smartPreviewBooks.length} book(s)
                </div>
              </div>
            )}
          </ClayCard>
        </div>
      </div>
    );
  }

  // Screen 18 — Individual Bookshelf (3D + Animated Sorting & Shuffling)
  if (currentScreen === 18) {
    const shelf = state.shelves.find((s) => s.id === selectedShelfId) || state.shelves[0];
    if (!shelf) return <EmptySanctuaryState title="Create your first custom bookshelf." actionLabel="Open Construction Studio" onAction={() => navigate(17)} />;

    const [editMode, setEditMode] = useState(false);
    const [undoStack, setUndoStack] = useState<BookshelfRecord["placements"][]>([]);
    const [redoStack, setRedoStack] = useState<BookshelfRecord["placements"][]>([]);
    const [workingPlacements, setWorkingPlacements] = useState(shelf.placements);
    const [selectedPlacementId, setSelectedPlacementId] = useState<string>(shelf.placements[0]?.bookId || "");
    const [sortKey, setSortKey] = useState<ShelfSortKey>("colour");
    const [showcase, setShowcase] = useState(false);

    const previewShelf = { ...shelf, placements: workingPlacements };

    const pushPlacements = (next: BookshelfRecord["placements"], note?: string) => {
      setUndoStack((u) => [...u, workingPlacements]);
      setRedoStack([]);
      setWorkingPlacements(next);
      if (note) showToast(note);
    };

    const selectedPl = workingPlacements.find((p) => p.bookId === selectedPlacementId);

    const nudgeSelected = (patch: Partial<BookshelfRecord["placements"][number]>) => {
      if (!selectedPl) return;
      const candidate = { ...selectedPl, ...patch };
      const check = validateShelfPlacement(previewShelf, candidate, activeBooks);
      if (!check.valid) {
        showToast(`Reverted invalid placement: ${check.reason}`);
        return;
      }
      pushPlacements(workingPlacements.map((p) => (p.bookId === selectedPl.bookId ? candidate : p)));
    };

    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader
          title={shelf.name}
          subtitle={`${shelf.style} · ${shelf.material} · ${workingPlacements.length} books placed across ${shelf.levels} levels`}
          screenNumber={18}
          right={
            <>
              <button type="button" className="clay-btn" onClick={() => setShowcase(!showcase)}>
                {showcase ? "Exit Showcase" : "Full-Screen Showcase"}
              </button>
              <button type="button" className="clay-btn" onClick={() => navigate(19, { shelfId: shelf.id })}>
                Decorate & Figurines
              </button>
              <button type="button" className="clay-btn" onClick={() => navigate(54, { shelfId: shelf.id })}>
                Create Widget
              </button>
            </>
          }
        />

        <ClayCard feature>
          <SanctuaryCanvas3D
            mode="individual_shelf"
            shelf={previewShelf}
            books={activeBooks}
            sanctuary={state.sanctuary}
            graphicsQuality={state.accountPrefs.graphicsQuality}
            reducedMotion={state.accountPrefs.reducedMotion}
            simplified2D={state.accountPrefs.simplified2D}
            dark={dark}
            height={showcase ? 520 : 390}
            onSelectBook={(id) => {
              if (editMode) setSelectedPlacementId(id);
              else navigate(12, { bookId: id });
            }}
          />
        </ClayCard>

        {/* Sorting & Shuffling Toolbar */}
        <ClayCard style={{ display: "grid", gap: 12 }}>
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap", alignItems: "center" }}>
            <select className="clay-input" style={{ width: "auto" }} value={sortKey} onChange={(e) => setSortKey(e.target.value as ShelfSortKey)}>
              <option value="colour">Sort by Colour (HSL Spine)</option>
              <option value="height">Sort by Height</option>
              <option value="thickness">Sort by Thickness</option>
              <option value="title">Sort by Title</option>
              <option value="author">Sort by Author</option>
              <option value="series">Sort by Series</option>
              <option value="genre">Sort by Genre</option>
              <option value="status">Sort by Status</option>
              <option value="date_added">Sort by Date Added</option>
              <option value="completion_date">Sort by Completion Date</option>
              <option value="rating">Sort by Rating</option>
            </select>
            <button
              type="button"
              className="clay-btn clay-btn-primary"
              onClick={() => pushPlacements(layoutShelfPlacements(previewShelf, activeBooks, sortKey), `Sorted shelf by ${sortKey}`)}
            >
              Sort
            </button>
            <button
              type="button"
              className="clay-btn"
              onClick={() => pushPlacements(layoutShelfPlacements(previewShelf, activeBooks, undefined, false, Date.now()), "Shuffled books without collisions")}
            >
              Shuffle
            </button>
            <button
              type="button"
              className="clay-btn"
              onClick={() => pushPlacements(shelf.originalPlacements.length ? shelf.originalPlacements : shelf.placements, "Restored original manual arrangement")}
            >
              Restore My Arrangement
            </button>
            <button
              type="button"
              className="clay-btn"
              disabled={undoStack.length === 0}
              onClick={() => {
                const prev = undoStack[undoStack.length - 1];
                setRedoStack((r) => [...r, workingPlacements]);
                setUndoStack((u) => u.slice(0, -1));
                setWorkingPlacements(prev);
              }}
            >
              Undo
            </button>
            <button
              type="button"
              className="clay-btn"
              disabled={redoStack.length === 0}
              onClick={() => {
                const next = redoStack[redoStack.length - 1];
                setUndoStack((u) => [...u, workingPlacements]);
                setRedoStack((r) => r.slice(0, -1));
                setWorkingPlacements(next);
              }}
            >
              Redo
            </button>
            <button
              type="button"
              className={`clay-btn ${editMode ? "clay-btn-brass" : ""}`}
              onClick={() => setEditMode(!editMode)}
            >
              {editMode ? "Editing Placements" : "Edit Mode"}
            </button>
            <button
              type="button"
              className="clay-btn clay-btn-forest"
              onClick={() => {
                mutateState((p) => ({
                  ...p,
                  shelves: p.shelves.map((s) =>
                    s.id === shelf.id ? { ...s, placements: workingPlacements, revision: s.revision + 1 } : s
                  ),
                }));
                showToast("Approved shelf arrangement saved.");
              }}
            >
              Save
            </button>
          </div>

          {editMode && selectedPl && (
            <div className="clay-recessed" style={{ padding: 12, display: "flex", gap: 10, flexWrap: "wrap", alignItems: "center" }}>
              <strong>Selected: {activeBooks.find((b) => b.id === selectedPl.bookId)?.title}</strong>
              <button type="button" className="clay-chip" onClick={() => nudgeSelected({ xOffset: Number((selectedPl.xOffset - 0.2).toFixed(2)) })}>← Left</button>
              <button type="button" className="clay-chip" onClick={() => nudgeSelected({ xOffset: Number((selectedPl.xOffset + 0.2).toFixed(2)) })}>Right →</button>
              <button type="button" className="clay-chip" onClick={() => nudgeSelected({ level: Math.min(shelf.levels - 1, selectedPl.level + 1) })}>Level Up</button>
              <button type="button" className="clay-chip" onClick={() => nudgeSelected({ level: Math.max(0, selectedPl.level - 1) })}>Level Down</button>
              <select
                className="clay-input"
                style={{ width: "auto" }}
                value={selectedPl.orientation}
                onChange={(e) => nudgeSelected({ orientation: e.target.value as BookOrientation })}
              >
                <option value="upright">Upright</option>
                <option value="front_facing">Front-facing</option>
                <option value="leaning_left">Leaning Left</option>
                <option value="leaning_right">Leaning Right</option>
                <option value="stacked">Horizontal Stack</option>
                <option value="pulled_forward">Pulled Forward</option>
              </select>
              <button
                type="button"
                className={`clay-chip ${selectedPl.pinned ? "active" : ""}`}
                onClick={() =>
                  pushPlacements(workingPlacements.map((p) => (p.bookId === selectedPl.bookId ? { ...p, pinned: !p.pinned } : p)))
                }
              >
                {selectedPl.pinned ? "Pinned (Protected from Sort)" : "Pin Position"}
              </button>
            </div>
          )}
        </ClayCard>
      </div>
    );
  }

  // Screen 19 — Decorations & Figurine Studio
  if (currentScreen === 19) {
    const shelf = state.shelves.find((s) => s.id === selectedShelfId) || state.shelves[0];
    const [activeFigIdx, setActiveFigIdx] = useState(0);
    const [aiInstruction, setAiInstruction] = useState("");
    const [figUndo, setFigUndo] = useState<FigurineConfig[]>([]);
    const currentFig = shelf?.figurines[activeFigIdx] || shelf?.figurines[0];

    const updateFigurine = (patch: Partial<FigurineConfig>) => {
      if (!shelf || !currentFig) return;
      setFigUndo((u) => [...u, currentFig]);
      const updated: FigurineConfig = { ...currentFig, ...patch, version: currentFig.version + 1 };
      mutateState((p) => ({
        ...p,
        shelves: p.shelves.map((s) =>
          s.id === shelf.id
            ? { ...s, figurines: s.figurines.map((f, idx) => (idx === activeFigIdx ? updated : f)) }
            : s
        ),
      }));
    };

    const runConversationalFigurineEdit = () => {
      if (!aiInstruction.trim() || !currentFig) return;
      const lower = aiInstruction.toLowerCase();
      const patch: Partial<FigurineConfig> = { provenance: "ai_edited" };
      if (/shelf edge|hanging|legs/.test(lower)) patch.pose = "Shelf-edge sitting (both legs)";
      else if (/one leg/.test(lower)) patch.pose = "Shelf-edge sitting (one leg)";
      else if (/sit/.test(lower)) patch.pose = "Sitting";
      else if (/stand/.test(lower)) patch.pose = "Standing";
      else if (/read/.test(lower)) patch.pose = "Reading";
      if (/black/.test(lower)) { patch.clothingColor = "#1B1B1E"; patch.cloakColor = "#2B2B30"; }
      if (/oxblood|red|burgundy/.test(lower)) { patch.clothingColor = "#6B2D25"; }
      if (/green|forest/.test(lower)) { patch.clothingColor = "#384F3E"; }
      if (/book/.test(lower)) { patch.accessory = "book"; patch.accessoryHand = /left/.test(lower) ? "left" : "right"; }
      if (/lantern/.test(lower)) { patch.accessory = "lantern"; }
      if (/sword/.test(lower)) { patch.accessory = "sword"; }
      if (/beside|left/.test(lower)) { patch.x = Math.max(-2.0, currentFig.x - 0.5); }
      if (/right/.test(lower)) { patch.x = Math.min(2.0, currentFig.x + 0.5); }
      updateFigurine(patch);
      showToast("Applied conversational figurine edit to existing rig.");
      setAiInstruction("");
    };

    const addDecoration = (assetKind: DecorationPlacement["assetKind"], label: string) => {
      if (!shelf) return;
      const dec: DecorationPlacement = {
        id: `dec-${Date.now()}`,
        assetKind,
        label,
        level: Math.min(shelf.levels - 1, shelf.decorations.length % shelf.levels),
        x: Number((((shelf.decorations.length % 5) - 2) * 0.72).toFixed(2)),
        y: assetKind === "fairy_lights" ? 0.72 : 0,
        z: assetKind === "fairy_lights" ? 0.25 : 0.08,
        rotationY: 0,
        scale: 1,
      };
      mutateState((p) => ({
        ...p,
        shelves: p.shelves.map((s) => (s.id === shelf.id ? { ...s, decorations: [...s.decorations, dec] } : s)),
      }));
      showToast(`Placed ${label} on shelf.`);
    };

    return (
      <div style={{ display: "grid", gap: 18 }}>
        <SectionHeader
          title="Decorations & Figurine Studio"
          subtitle="Articulated 3D figurines, shelf-edge poses, fairy lights & character discovery"
          screenNumber={19}
          right={
            <button type="button" className="clay-btn clay-btn-brass" onClick={() => navigate(69)}>
              Discover Literary Characters
            </button>
          }
        />

        {shelf && (
          <ClayCard feature>
            <SanctuaryCanvas3D
              mode="individual_shelf"
              shelf={shelf}
              books={activeBooks}
              sanctuary={state.sanctuary}
              dark={dark}
              height={360}
            />
          </ClayCard>
        )}

        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(300px, 1fr))", gap: 16 }}>
          {/* Decorations Palette */}
          <ClayCard style={{ display: "grid", gap: 12 }}>
            <h3 className="font-serif" style={{ margin: 0 }}>Shelf Decorations</h3>
            <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
              <button type="button" className="clay-btn" onClick={() => addDecoration("plant_ivy", "Trailing Ivy")}>+ Ivy</button>
              <button type="button" className="clay-btn" onClick={() => addDecoration("plant_fern", "Fern")}>+ Fern</button>
              <button type="button" className="clay-btn" onClick={() => addDecoration("plant_bonsai", "Bonsai")}>+ Bonsai</button>
              <button type="button" className="clay-btn" onClick={() => addDecoration("candle", "Beeswax Candle")}>+ Candle</button>
              <button type="button" className="clay-btn" onClick={() => addDecoration("fairy_lights", "Fairy Lights")}>+ Fairy Lights</button>
              <button type="button" className="clay-btn" onClick={() => addDecoration("ornament_globe", "Brass Globe")}>+ Globe</button>
            </div>
            {shelf && shelf.decorations.length > 0 && (
              <div style={{ display: "grid", gap: 6 }}>
                {shelf.decorations.map((d) => (
                  <div key={d.id} className="clay-recessed" style={{ padding: "8px 12px", display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                    <span style={{ fontSize: 13 }}>{d.label} (Lvl {d.level + 1})</span>
                    <button
                      type="button"
                      className="clay-chip"
                      onClick={() =>
                        mutateState((p) => ({
                          ...p,
                          shelves: p.shelves.map((s) =>
                            s.id === shelf.id ? { ...s, decorations: s.decorations.filter((x) => x.id !== d.id) } : s
                          ),
                        }))
                      }
                    >
                      Remove
                    </button>
                  </div>
                ))}
              </div>
            )}
          </ClayCard>

          {/* Figurine Customizer & Conversational Editor */}
          {currentFig && (
            <ClayCard style={{ display: "grid", gap: 12 }}>
              <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                <h3 className="font-serif" style={{ margin: 0 }}>Figurine: {currentFig.name}</h3>
                {figUndo.length > 0 && (
                  <button
                    type="button"
                    className="clay-chip"
                    onClick={() => {
                      const prev = figUndo[figUndo.length - 1];
                      setFigUndo((u) => u.slice(0, -1));
                      mutateState((p) => ({
                        ...p,
                        shelves: p.shelves.map((s) =>
                          s.id === shelf?.id
                            ? { ...s, figurines: s.figurines.map((f, idx) => (idx === activeFigIdx ? prev : f)) }
                            : s
                        ),
                      }));
                    }}
                  >
                    Undo Pose (v{currentFig.version})
                  </button>
                )}
              </div>

              <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
                {shelf?.figurines.map((f, idx) => (
                  <button key={f.id} type="button" className={`clay-chip ${idx === activeFigIdx ? "active" : ""}`} onClick={() => setActiveFigIdx(idx)}>
                    {f.name}
                  </button>
                ))}
              </div>

              <select className="clay-input" value={currentFig.style} onChange={(e) => updateFigurine({ style: e.target.value as FigurineStyle })}>
                {FIGURINE_STYLES.map((st) => <option key={st} value={st}>{st}</option>)}
              </select>

              <select className="clay-input" value={currentFig.pose} onChange={(e) => updateFigurine({ pose: e.target.value as FigurinePose })}>
                {FIGURINE_POSES.map((po) => <option key={po} value={po}>{po}</option>)}
              </select>

              <div style={{ display: "flex", gap: 10, flexWrap: "wrap", fontSize: 13 }}>
                <label>Clothing <input type="color" value={currentFig.clothingColor} onChange={(e) => updateFigurine({ clothingColor: e.target.value })} /></label>
                <label>Cloak <input type="color" value={currentFig.cloakColor} onChange={(e) => updateFigurine({ cloakColor: e.target.value })} /></label>
                <label>Hair <input type="color" value={currentFig.hairColor} onChange={(e) => updateFigurine({ hairColor: e.target.value })} /></label>
              </div>

              <label style={{ fontSize: 12 }}>
                Shelf Horizontal Position ({currentFig.x.toFixed(2)})
                <input type="range" min={-2.2} max={2.2} step={0.05} value={currentFig.x} onChange={(e) => updateFigurine({ x: Number(e.target.value) })} style={{ width: "100%" }} />
              </label>

              <div style={{ display: "flex", gap: 8 }}>
                <input
                  className="clay-input"
                  placeholder="e.g. Make him sit on the shelf edge with his legs hanging down"
                  value={aiInstruction}
                  onChange={(e) => setAiInstruction(e.target.value)}
                />
                <button type="button" className="clay-btn clay-btn-primary" onClick={runConversationalFigurineEdit}>
                  AI Edit
                </button>
              </div>
            </ClayCard>
          )}
        </div>
      </div>
    );
  }

  // Screen 20 — Currently Reading
  if (currentScreen === 20) {
    const active = activeBooks.filter((b) => b.readingStatus === "CURRENTLY_READING" || b.readingStatus === "CURRENTLY_LISTENING");
    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader title="Currently Reading & Listening" subtitle="Active journeys with seamless format switching" screenNumber={20} />
        {active.length === 0 ? (
          <EmptySanctuaryState title="Your next adventure is waiting." actionLabel="Open TBR Queue" onAction={() => navigate(21)} />
        ) : (
          active.map((b) => (
            <ClayCard key={b.id} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 14 }}>
              <div>
                <h3 className="font-serif" style={{ margin: 0 }}>{b.title}</h3>
                <div style={{ fontSize: 13, color: "var(--text-meta)" }}>
                  {b.author} · {b.progressPercent}% · Started {b.startedAt || "recently"}
                </div>
              </div>
              <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(26, { bookId: b.id })}>Continue Reading</button>
                <button type="button" className="clay-btn clay-btn-forest" onClick={() => navigate(32, { bookId: b.id })}>Continue Listening</button>
                <button
                  type="button"
                  className="clay-btn clay-btn-brass"
                  onClick={() => {
                    mutateState((p) => ({
                      ...p,
                      books: p.books.map((x) =>
                        x.id === b.id ? { ...x, readingStatus: "COMPLETED", progressPercent: 100, currentPage: x.totalPages, completedAt: new Date().toISOString().slice(0, 10) } : x
                      ),
                    }));
                    showToast(`Sealed "${b.title}" as Completed!`);
                  }}
                >
                  Mark Completed
                </button>
                <button type="button" className="clay-btn" onClick={() => navigate(24, { bookId: b.id })}>Mark DNF</button>
              </div>
            </ClayCard>
          ))
        )}
      </div>
    );
  }

  // Screen 21 — TBR Queue
  if (currentScreen === 21) {
    const tbr = activeBooks.filter((b) => b.readingStatus === "TBR");
    const [pickedId, setPickedId] = useState<string | null>(null);
    const picked = tbr.find((b) => b.id === pickedId);

    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader
          title="To Be Read (TBR)"
          subtitle="Prioritized queue & AI Pick My Next Book"
          screenNumber={21}
          right={
            <button
              type="button"
              className="clay-btn clay-btn-brass"
              onClick={() => {
                if (tbr.length === 0) return showToast("Your TBR is empty.");
                const candidate = tbr.find((b) => b.tbrPriority === "NEXT_UP") || tbr[Math.floor(Math.random() * tbr.length)];
                setPickedId(candidate.id);
              }}
            >
              Pick My Next Book (AI)
            </button>
          }
        />

        {picked && (
          <ClayCard feature style={{ border: "2px solid var(--brass)", display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 14 }}>
            <div>
              <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--brass)" }}>CHOSEN FROM YOUR ELIGIBLE TBR</div>
              <h2 className="font-serif" style={{ margin: "4px 0" }}>{picked.title}</h2>
              <div style={{ fontSize: 13 }}>{picked.author} · {picked.totalPages} pages · {picked.genres.join(", ")}</div>
            </div>
            <div style={{ display: "flex", gap: 8 }}>
              <button
                type="button"
                className="clay-btn clay-btn-primary"
                onClick={() => {
                  mutateState((p) => ({
                    ...p,
                    books: p.books.map((b) => (b.id === picked.id ? { ...b, readingStatus: "CURRENTLY_READING", startedAt: new Date().toISOString().slice(0, 10) } : b)),
                  }));
                  setPickedId(null);
                  navigate(26, { bookId: picked.id });
                }}
              >
                Start Reading
              </button>
              <button type="button" className="clay-btn" onClick={() => setPickedId(tbr[(tbr.indexOf(picked) + 1) % tbr.length]?.id || null)}>
                Pick Another
              </button>
              <button type="button" className="clay-btn" onClick={() => setPickedId(null)}>Cancel</button>
            </div>
          </ClayCard>
        )}

        {tbr.length === 0 ? (
          <EmptySanctuaryState title="Your next adventure is waiting." actionLabel="Discover Books" onAction={() => navigate(9)} />
        ) : (
          tbr.map((b) => (
            <ClayCard key={b.id} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 12 }}>
              <div>
                <strong className="font-serif" style={{ fontSize: 18 }}>{b.title}</strong>
                <div style={{ fontSize: 13, color: "var(--text-meta)" }}>{b.author} · {b.totalPages} pages · {b.genres.join(", ")}</div>
              </div>
              <div style={{ display: "flex", gap: 8, alignItems: "center" }}>
                <select
                  className="clay-input"
                  style={{ width: "auto" }}
                  value={b.tbrPriority}
                  onChange={(e) =>
                    mutateState((p) => ({
                      ...p,
                      books: p.books.map((x) => (x.id === b.id ? { ...x, tbrPriority: e.target.value as typeof b.tbrPriority } : x)),
                    }))
                  }
                >
                  <option value="NEXT_UP">Next Up</option>
                  <option value="HIGH">High Priority</option>
                  <option value="NORMAL">Normal</option>
                  <option value="SOMEDAY">Someday</option>
                </select>
                <button type="button" className="clay-btn" onClick={() => navigate(12, { bookId: b.id })}>View Details</button>
              </div>
            </ClayCard>
          ))
        )}
      </div>
    );
  }

  // Screen 22 — Completed
  if (currentScreen === 22) {
    const done = activeBooks.filter((b) => b.readingStatus === "COMPLETED");
    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader title="Completed Stories" subtitle="Wax-seal archive & reread cycles" screenNumber={22} />
        {done.map((b) => (
          <ClayCard key={b.id} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 12 }}>
            <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
              <WaxSealBadge size={40} />
              <div>
                <h3 className="font-serif" style={{ margin: 0 }}>{b.title}</h3>
                <div style={{ fontSize: 13, color: "var(--text-meta)" }}>
                  {b.author} · Completed {b.completedAt || "2026"} · {b.cycles.length} cycle(s)
                </div>
                {b.rating > 0 && <StarRatingDisplay rating={b.rating} />}
              </div>
            </div>
            <div style={{ display: "flex", gap: 8 }}>
              <button type="button" className="clay-btn clay-btn-brass" onClick={() => navigate(28, { bookId: b.id })}>
                Illustrated Review
              </button>
              <button
                type="button"
                className="clay-btn"
                onClick={() => {
                  const nextNum = b.cycles.length + 1;
                  const cId = `cycle-${b.id}-${nextNum}`;
                  mutateState((p) => ({
                    ...p,
                    books: p.books.map((x) =>
                      x.id === b.id
                        ? {
                            ...x,
                            readingStatus: "CURRENTLY_READING",
                            currentPage: 0,
                            progressPercent: 0,
                            currentCycleId: cId,
                            cycles: [...x.cycles, { id: cId, cycleNumber: nextNum, startedAt: new Date().toISOString().slice(0, 10), format: "Ebook" }],
                          }
                        : x
                    ),
                  }));
                  showToast(`Started Reread Cycle #${nextNum} for "${b.title}".`);
                }}
              >
                Read Again
              </button>
            </div>
          </ClayCard>
        ))}
      </div>
    );
  }

  // Screen 23 — DNF (Unfinished Stories)
  if (currentScreen === 23) {
    const dnfBooks = activeBooks.filter((b) => b.readingStatus === "DNF");
    return (
      <div style={{ display: "grid", gap: 16 }}>
        <SectionHeader title="Unfinished Stories" subtitle="Preserved stopping places without losing your history" screenNumber={23} />
        {dnfBooks.length === 0 ? (
          <ClayCard><p style={{ margin: 0 }}>No unfinished stories right now.</p></ClayCard>
        ) : (
          dnfBooks.map((b) => (
            <ClayCard key={b.id} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 12 }}>
              <div>
                <h3 className="font-serif" style={{ margin: 0 }}>{b.title}</h3>
                <div style={{ fontSize: 13, color: "var(--text-meta)" }}>
                  Stopped at {b.dnfLocation || `Page ${b.currentPage}`} ({b.progressPercent}%) · {b.dnfAt || ""}
                </div>
                {b.dnfReason && <p style={{ fontSize: 13, margin: "6px 0 0" }}>Reason: {b.dnfReason}</p>}
              </div>
              <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                <button
                  type="button"
                  className="clay-btn clay-btn-primary"
                  onClick={() => {
                    mutateState((p) => ({ ...p, books: p.books.map((x) => (x.id === b.id ? { ...x, readingStatus: "CURRENTLY_READING" } : x)) }));
                    navigate(26, { bookId: b.id });
                  }}
                >
                  Resume Reading
                </button>
                <button
                  type="button"
                  className="clay-btn"
                  onClick={() => mutateState((p) => ({ ...p, books: p.books.map((x) => (x.id === b.id ? { ...x, readingStatus: "TBR" } : x)) }))}
                >
                  Move to TBR
                </button>
                <button type="button" className="clay-btn" onClick={() => navigate(24, { bookId: b.id })}>
                  Replay Ice Cinematic
                </button>
              </div>
            </ClayCard>
          ))
        )}
      </div>
    );
  }

  // Screen 24 — DNF Ice-Freezing Cinematic
  const target = activeBooks.find((b) => b.id === selectedBookId) || activeBooks[0];
  const [reason, setReason] = useState(target?.dnfReason || "Not the right season for this story.");
  const [frost, setFrost] = useState(state.accountPrefs.reducedMotion ? 1 : 0.08);
  const [confirmed, setConfirmed] = useState(false);

  useEffect(() => {
    if (!confirmed || state.accountPrefs.reducedMotion) return;
    const id = setInterval(() => {
      setFrost((f) => (f >= 1 ? 1 : Math.min(1, f + 0.045)));
    }, 90);
    return () => clearInterval(id);
  }, [confirmed, state.accountPrefs.reducedMotion]);

  return (
    <div style={{ maxWidth: 760, margin: "0 auto", display: "grid", gap: 16 }}>
      <SectionHeader title="Did Not Finish" subtitle="Your place in this story will be preserved" screenNumber={24} />
      <ClayCard feature style={{ display: "grid", gap: 14 }}>
        <SanctuaryCanvas3D
          mode="dnf_freeze"
          books={state.books}
          selectedBook={target}
          frostAmount={frost}
          reducedMotion={state.accountPrefs.reducedMotion}
          dark
          height={340}
        />
        {!confirmed ? (
          <>
            <p style={{ margin: 0 }}>
              Confirming DNF preserves your exact stopping location ({target?.currentPage}/{target?.totalPages} pages · {target?.progressPercent}%) and all Journal entries. Cancelling now makes no changes.
            </p>
            <input className="clay-input" value={reason} onChange={(e) => setReason(e.target.value)} placeholder="Optional reason for stepping away" />
            <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
              <button
                type="button"
                className="clay-btn clay-btn-primary"
                onClick={() => {
                  if (!target) return;
                  mutateState((p) => ({
                    ...p,
                    books: p.books.map((b) =>
                      b.id === target.id
                        ? {
                            ...b,
                            readingStatus: "DNF",
                            dnfReason: reason,
                            dnfLocation: `Page ${b.currentPage} (${b.progressPercent}%)`,
                            dnfAt: new Date().toISOString().slice(0, 10),
                          }
                        : b
                    ),
                  }));
                  setConfirmed(true);
                  if (state.accountPrefs.reducedMotion) setFrost(1);
                }}
              >
                Confirm DNF & Freeze Place
              </button>
              <button type="button" className="clay-btn" onClick={() => navigate(12, { bookId: target?.id })}>
                Cancel (No Change)
              </button>
            </div>
          </>
        ) : (
          <div style={{ textAlign: "center" }}>
            <h3 className="font-serif" style={{ margin: "4px 0" }}>Your place in this story has been saved.</h3>
            <div style={{ display: "flex", gap: 10, justifyContent: "center", marginTop: 12, flexWrap: "wrap" }}>
              <button type="button" className="clay-btn" onClick={() => setFrost(1)}>Skip Animation</button>
              <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(23)}>View Unfinished Stories</button>
              <button type="button" className="clay-btn" onClick={() => navigate(7)}>Return to Library</button>
            </div>
          </div>
        )}
      </ClayCard>
    </div>
  );
};
