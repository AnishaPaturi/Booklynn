import React, { useCallback, useEffect, useState } from "react";
import {
  ActivityIndicator,
  Modal,
  Platform,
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
import type { Book } from "../library/model";
import {
  composeGroundedReviewDocument,
  synthesizeBookReviewDesign,
} from "./reviewThemes";
import { ReviewPageRenderer } from "./ReviewPageRenderer";
import {
  exportReviewPdf,
  exportReviewPng,
  shareReviewTextOrNative,
  type PagePaperSize,
} from "./reviewExport";
import type {
  AnnotationEntry,
  BookNoteEntry,
  HighlightEntry,
  IllustratedReviewDesign,
  IllustratedReviewDocument,
  IllustratedReviewRecord,
  ReadingSessionRecord,
  ReviewDecoration,
  ReviewDecorationMotif,
  ReviewSectionId,
} from "./types";

type ReviewVersionRow = {
  id: string;
  version: number;
  document_json: string;
  design_json: string;
  change_summary?: string;
  edited_by: string;
  created_at: string;
};

type Props = {
  token: string;
  dark: boolean;
  book: Book;
  existingReview?: IllustratedReviewRecord;
  aiConsentGranted: boolean;
  onGrantAiConsent: () => void;
  onSaved: (review: IllustratedReviewRecord) => Promise<void>;
  onBack: () => void;
};

const MOTIFS: ReviewDecorationMotif[] = [
  "pressed_flower",
  "botanical_sprig",
  "heart",
  "flask",
  "atom",
  "dragon",
  "celestial_stars",
  "crescent_moon",
  "mountains",
  "antique_letter",
  "wax_seal",
  "ribbon",
  "gothic_flourish",
  "handwritten_arrow",
  "brush_stroke",
  "fantasy_sword",
];

const PALETTE_PRESETS: { name: string; palette: IllustratedReviewDesign["palette"]; texture: IllustratedReviewDesign["paperTexture"] }[] = [
  {
    name: "Romantic Blush & Blue",
    texture: "notebook_ruled",
    palette: {
      bg: "#F6EFF0",
      paper: "#FCF9F6",
      ink: "#1E2D44",
      body: "#343238",
      meta: "#756871",
      accent: "#3B6C9E",
      secondary: "#D98A9C",
      brushStroke: "#9BBCE0",
      quoteBg: "#F3E5E9",
    },
  },
  {
    name: "Dragon Gold & Parchment",
    texture: "aged_parchment",
    palette: {
      bg: "#EFE3C8",
      paper: "#F7EEDB",
      ink: "#231B15",
      body: "#382B22",
      meta: "#725B47",
      accent: "#B88E38",
      secondary: "#6B2D25",
      brushStroke: "#D9BA73",
      quoteBg: "#EADAC0",
    },
  },
  {
    name: "Midnight Starlight",
    texture: "midnight_vellum",
    palette: {
      bg: "#161B2E",
      paper: "#1F2640",
      ink: "#F2EFEA",
      body: "#D5D9E8",
      meta: "#9CA7C9",
      accent: "#9F84D6",
      secondary: "#C6D2E6",
      brushStroke: "#3C4672",
      quoteBg: "#283052",
    },
  },
  {
    name: "Burgundy Dramatic",
    texture: "aged_parchment",
    palette: {
      bg: "#23191A",
      paper: "#2F2123",
      ink: "#F6ECE8",
      body: "#DED0CC",
      meta: "#AC9490",
      accent: "#A84438",
      secondary: "#C29B47",
      brushStroke: "#5E2326",
      quoteBg: "#3C282B",
    },
  },
  {
    name: "Botanical Sage",
    texture: "linen_cream",
    palette: {
      bg: "#EAEFE6",
      paper: "#F8FAF5",
      ink: "#1E2B22",
      body: "#344438",
      meta: "#687B6C",
      accent: "#384F3E",
      secondary: "#9C7A4C",
      brushStroke: "#BDD0BE",
      quoteBg: "#E3ECE3",
    },
  },
];

export function IllustratedReviewStudio({
  token,
  dark,
  book,
  existingReview,
  aiConsentGranted,
  onGrantAiConsent,
  onSaved,
  onBack,
}: Props) {
  const c = palette(dark);
  const { width } = useWindowDimensions();
  const wide = width >= 980;

  const [record, setRecord] = useState<IllustratedReviewRecord | undefined>(existingReview);
  const [history, setHistory] = useState<
    { doc: IllustratedReviewDocument; design: IllustratedReviewDesign; label: string }[]
  >([]);
  const [histIdx, setHistIdx] = useState(0);

  const [highlights, setHighlights] = useState<HighlightEntry[]>([]);
  const [annotations, setAnnotations] = useState<AnnotationEntry[]>([]);
  const [notes, setNotes] = useState<BookNoteEntry[]>([]);
  const [sessions, setSessions] = useState<ReadingSessionRecord[]>([]);
  const [versions, setVersions] = useState<ReviewVersionRow[]>([]);
  const [allBookReviews, setAllBookReviews] = useState<IllustratedReviewRecord[]>([]);

  const [scope, setScope] = useState<"CURRENT_SESSION" | "ALL_HISTORY" | "SELECTED_SESSIONS">(
    existingReview?.source_scope || "CURRENT_SESSION",
  );
  const [editorTab, setEditorTab] = useState<"content" | "design" | "decor" | "ai" | "versions">("content");
  const [selectedSection, setSelectedSection] = useState<ReviewSectionId>("myReview");
  const [selectedDecId, setSelectedDecId] = useState<string>("");
  const [previewScale, setPreviewScale] = useState(1);
  const [fullscreen, setFullscreen] = useState(false);
  const [shareWithDearLife, setShareWithDearLife] = useState(false);
  const [hidePrivateDates, setHidePrivateDates] = useState(false);
  const [paperSize, setPaperSize] = useState<PagePaperSize>("A4");

  const [aiInstruction, setAiInstruction] = useState("");
  const [recentAiEdits, setRecentAiEdits] = useState<string[]>([]);
  const [pendingAiPatch, setPendingAiPatch] = useState<{
    summary: string;
    doc: IllustratedReviewDocument;
    design: IllustratedReviewDesign;
  } | null>(null);

  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState("");
  const [compareReview, setCompareReview] = useState<IllustratedReviewRecord | null>(null);

  const cur = history[histIdx];
  const doc = cur?.doc;
  const design = cur?.design;

  const loadJournalAndInit = useCallback(async () => {
    setLoading(true);
    try {
      const [j, sessList, reviewsList] = await Promise.all([
        api<{
          highlights: HighlightEntry[];
          annotations: AnnotationEntry[];
          notes: BookNoteEntry[];
          illustratedReviews: IllustratedReviewRecord[];
        }>(`/journal/books/${book.id}`, token),
        api<ReadingSessionRecord[]>(`/reading-sessions/books/${book.id}`, token).catch(() => []),
        api<IllustratedReviewRecord[]>(`/books/${book.id}/illustrated-reviews`, token).catch(() => []),
      ]);
      setHighlights(j.highlights || []);
      setAnnotations(j.annotations || []);
      setNotes(j.notes || []);
      setSessions(sessList);
      setAllBookReviews(reviewsList);

      if (existingReview) {
        const privacy = JSON.parse(existingReview.privacy_settings || "{}");
        setShareWithDearLife(privacy?.shareWithDearLife === true);
        setHidePrivateDates(privacy?.hidePrivateDates === true);
        const parsedDoc = JSON.parse(existingReview.document_json) as IllustratedReviewDocument;
        const parsedDesign = JSON.parse(existingReview.design_json) as IllustratedReviewDesign;
        setHistory([{ doc: parsedDoc, design: parsedDesign, label: "Loaded" }]);
        setHistIdx(0);
        setSelectedDecId(parsedDesign.decorations[0]?.id || "");
        const vers = await api<ReviewVersionRow[]>(
          `/books/${book.id}/illustrated-reviews/${existingReview.id}/versions`,
          token,
        ).catch(() => []);
        setVersions(vers);
      } else {
        setShareWithDearLife(false);
        setHidePrivateDates(false);
        const grounded = composeGroundedReviewDocument({
          book,
          highlights: j.highlights || [],
          annotations: j.annotations || [],
          notes: j.notes || [],
          sessions: sessList,
          scopeLabel: scope,
        });
        const synthesized = synthesizeBookReviewDesign(book, {
          highlights: j.highlights,
          notes: j.notes,
        });
        setHistory([{ doc: grounded.document, design: synthesized, label: "Initial grounded draft" }]);
        setHistIdx(0);
        setSelectedDecId(synthesized.decorations[0]?.id || "");
      }
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not load Journal inputs.");
    } finally {
      setLoading(false);
    }
  }, [book, existingReview, scope, token]);

  useEffect(() => {
    void loadJournalAndInit();
  }, [loadJournalAndInit]);

  function pushEdit(
    nextDoc: IllustratedReviewDocument,
    nextDesign: IllustratedReviewDesign,
    label: string,
  ) {
    const trimmed = history.slice(0, histIdx + 1);
    const updated = [...trimmed.slice(-29), { doc: nextDoc, design: nextDesign, label }];
    setHistory(updated);
    setHistIdx(updated.length - 1);
  }

  function updateDoc(patch: Partial<IllustratedReviewDocument>, label = "Edit content") {
    if (!doc || !design) return;
    pushEdit({ ...doc, ...patch }, design, label);
  }

  function updateSection(id: ReviewSectionId, patch: Partial<IllustratedReviewDocument["sections"][ReviewSectionId]>) {
    if (!doc || !design) return;
    pushEdit(
      {
        ...doc,
        sections: {
          ...doc.sections,
          [id]: { ...doc.sections[id], ...patch },
        },
      },
      design,
      `Edit ${doc.sections[id].heading}`,
    );
  }

  function moveSectionOrder(id: ReviewSectionId, delta: -1 | 1) {
    if (!doc || !design) return;
    const idx = doc.sectionOrder.indexOf(id);
    const target = idx + delta;
    if (idx < 0 || target < 0 || target >= doc.sectionOrder.length) return;
    const nextOrder = [...doc.sectionOrder];
    const [removed] = nextOrder.splice(idx, 1);
    nextOrder.splice(target, 0, removed);
    updateDoc({ sectionOrder: nextOrder }, "Reorder sections");
  }

  function updateDesign(patch: Partial<IllustratedReviewDesign>, label = "Edit design") {
    if (!doc || !design) return;
    pushEdit(doc, { ...design, ...patch }, label);
  }

  function addDecoration(motif: ReviewDecorationMotif) {
    if (!doc || !design) return;
    const dec: ReviewDecoration = {
      id: `dec-${Date.now()}`,
      motif,
      x: 50,
      y: 50,
      scale: 1,
      rotation: 0,
      opacity: 0.85,
      color: design.palette.accent,
    };
    updateDesign({ decorations: [...design.decorations, dec] }, `Add ${motif}`);
    setSelectedDecId(dec.id);
  }

  function updateDecoration(id: string, patch: Partial<ReviewDecoration>) {
    if (!doc || !design) return;
    updateDesign(
      {
        decorations: design.decorations.map((d) => (d.id === id ? { ...d, ...patch } : d)),
      },
      "Adjust decoration",
    );
  }

  async function persistReview(useAi: boolean) {
    if (!doc || !design || busy) return;
    if (useAi && shareWithDearLife && !record) {
      setNotice("Turn off Dear Life sharing before generating a draft. Review the result before sharing it.");
      return;
    }
    if (useAi && !aiConsentGranted) {
      setNotice("Confirm permission to send your Journal notes to the AI provider first.");
      return;
    }
    setBusy(true);
    setNotice("");
    try {
      if (!record) {
        const res = await api<{
          review: IllustratedReviewRecord;
          generationStatus: string;
          message: string;
        }>(`/books/${book.id}/illustrated-reviews`, token, {
          sourceScope: scope,
          titleHeading: doc.titleHeading,
          ratingStars: doc.ratingStars,
          recommendationVerdict: doc.recommendationVerdict || null,
          document: doc,
          design,
          sourceEntryIds: [...highlights.map((h) => h.id), ...notes.map((n) => n.id)],
          privacySettings: { hidePrivateDates, shareWithDearLife },
          useAiGeneration: useAi,
          consentGranted: aiConsentGranted,
          idempotencyKey: randomUUID(),
        });
        setRecord(res.review);
        setNotice(res.message);
        const parsedDoc = JSON.parse(res.review.document_json) as IllustratedReviewDocument;
        const parsedDesign = JSON.parse(res.review.design_json) as IllustratedReviewDesign;
        pushEdit(parsedDoc, parsedDesign, useAi ? "AI generation" : "Saved draft");
        await onSaved(res.review);
      } else {
        const saved = await api<IllustratedReviewRecord>(
          `/books/${book.id}/illustrated-reviews/${record.id}`,
          token,
          {
            titleHeading: doc.titleHeading,
            ratingStars: doc.ratingStars,
            recommendationVerdict: doc.recommendationVerdict || null,
            document: doc,
            design,
            privacySettings: { hidePrivateDates, shareWithDearLife },
            changeSummary: cur.label,
            expectedVersion: record.version,
          },
          undefined,
          false,
          "PUT",
        );
        setRecord(saved);
        const vers = await api<ReviewVersionRow[]>(
          `/books/${book.id}/illustrated-reviews/${saved.id}/versions`,
          token,
        ).catch(() => []);
        setVersions(vers);
        setNotice(`Saved version v${saved.version}.`);
        await onSaved(saved);
      }
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not save review.");
    } finally {
      setBusy(false);
    }
  }

  async function requestAiEdit() {
    if (!doc || !design || !aiInstruction.trim() || busy) return;
    if (!record) {
      setNotice("Save this review draft first before applying conversational AI edits.");
      return;
    }
    if (!aiConsentGranted) {
      setNotice("Grant AI permission below before sending your review draft to the AI editor.");
      return;
    }
    setBusy(true);
    setNotice("");
    try {
      const res = await api<{
        status: string;
        message?: string;
        summary?: string;
        documentPatch?: Partial<IllustratedReviewDocument>;
        designPatch?: Partial<IllustratedReviewDesign>;
      }>(`/books/${book.id}/illustrated-reviews/${record.id}/ai-edit`, token, {
        instruction: aiInstruction.trim(),
        currentDocument: doc,
        currentDesign: design,
        recentInstructions: recentAiEdits.slice(-6),
        consentGranted: aiConsentGranted,
      });
      if (res.status !== "COMPLETED") {
        setNotice(res.message || `Conversational AI status: ${res.status}`);
        return;
      }
      const nextDoc = { ...doc, ...(res.documentPatch || {}) };
      const nextDesign = { ...design, ...(res.designPatch || {}) };
      setPendingAiPatch({
        summary: res.summary || aiInstruction.trim(),
        doc: nextDoc,
        design: nextDesign,
      });
      setRecentAiEdits((old) => [...old, aiInstruction.trim()]);
      setAiInstruction("");
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Conversational edit failed.");
    } finally {
      setBusy(false);
    }
  }

  async function restoreVersion(ver: number) {
    if (!record || busy) return;
    setBusy(true);
    try {
      const restored = await api<IllustratedReviewRecord>(
        `/books/${book.id}/illustrated-reviews/${record.id}/restore/${ver}`,
        token,
        {},
      );
      setRecord(restored);
      const parsedDoc = JSON.parse(restored.document_json) as IllustratedReviewDocument;
      const parsedDesign = JSON.parse(restored.design_json) as IllustratedReviewDesign;
      pushEdit(parsedDoc, parsedDesign, `Restored v${ver}`);
      const vers = await api<ReviewVersionRow[]>(
        `/books/${book.id}/illustrated-reviews/${restored.id}/versions`,
        token,
      ).catch(() => []);
      setVersions(vers);
      setNotice(`Restored version v${ver} as v${restored.version}.`);
      await onSaved(restored);
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not restore version.");
    } finally {
      setBusy(false);
    }
  }

  if (loading || !doc || !design) {
    return (
      <View style={{ padding: 30, alignItems: "center", gap: 10 }}>
        <ActivityIndicator color={c.brass} />
        <Text style={{ color: c.meta }}>Composing personalized scrapbook page…</Text>
      </View>
    );
  }

  const pageWidth = Math.min(680, Math.round((wide ? Math.min(460, Math.max(340, (width - 240) * 0.48)) : width - 36) * previewScale));
  const selectedDec = design.decorations.find((d) => d.id === selectedDecId);

  const chip = (label: string, on: boolean, onPress: () => void) => (
    <Pressable
      key={label}
      onPress={onPress}
      style={{
        paddingHorizontal: 10,
        paddingVertical: 7,
        borderRadius: 8,
        backgroundColor: on ? c.accent : c.well,
        borderWidth: 1,
        borderColor: on ? c.accent : c.line,
      }}
    >
      <Text style={{ color: on ? "#fffaf1" : c.ink, fontSize: 12 }}>{label}</Text>
    </Pressable>
  );

  return (
    <View style={{ gap: 14 }}>
      {/* Top Bar */}
      <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 8 }}>
        <View style={{ flexDirection: "row", alignItems: "center", gap: 8 }}>
          <Pressable onPress={onBack} style={{ paddingHorizontal: 11, paddingVertical: 8, backgroundColor: c.well, borderRadius: 8 }}>
            <Text style={{ color: c.ink, fontSize: 13 }}>‹ Back</Text>
          </Pressable>
          <View>
            <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>
              ILLUSTRATED BOOK REVIEW STUDIO {record ? `· v${record.version}` : "· UNSAVED DRAFT"}
            </Text>
            <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>
              {book.title}
            </Text>
          </View>
        </View>

        <View style={{ flexDirection: "row", gap: 7, flexWrap: "wrap" }}>
          <Pressable
            disabled={histIdx === 0}
            onPress={() => setHistIdx((i) => Math.max(0, i - 1))}
            style={{ paddingHorizontal: 10, paddingVertical: 8, backgroundColor: c.well, borderRadius: 8, opacity: histIdx === 0 ? 0.4 : 1 }}
          >
            <Text style={{ color: c.ink, fontSize: 12 }}>Undo</Text>
          </Pressable>
          <Pressable
            disabled={histIdx >= history.length - 1}
            onPress={() => setHistIdx((i) => Math.min(history.length - 1, i + 1))}
            style={{ paddingHorizontal: 10, paddingVertical: 8, backgroundColor: c.well, borderRadius: 8, opacity: histIdx >= history.length - 1 ? 0.4 : 1 }}
          >
            <Text style={{ color: c.ink, fontSize: 12 }}>Redo</Text>
          </Pressable>
          <Pressable
            onPress={() => setFullscreen(true)}
            style={{ paddingHorizontal: 10, paddingVertical: 8, backgroundColor: c.well, borderRadius: 8 }}
          >
            <Text style={{ color: c.ink, fontSize: 12 }}>Full Screen</Text>
          </Pressable>
          {!record && (
            <Pressable
              disabled={busy}
              onPress={() => void persistReview(true)}
              style={{ paddingHorizontal: 11, paddingVertical: 8, backgroundColor: c.brass, borderRadius: 8 }}
            >
              <Text style={{ color: "#241812", fontSize: 12, fontWeight: "600" }}>
                ✦ Generate with AI
              </Text>
            </Pressable>
          )}
          <Pressable
            disabled={busy}
            onPress={() => void persistReview(false)}
            style={{ paddingHorizontal: 14, paddingVertical: 8, backgroundColor: c.accent, borderRadius: 8 }}
          >
            <Text style={{ color: "#fffaf1", fontSize: 12, fontWeight: "600" }}>
              {busy ? "Saving…" : record ? "Save Changes" : "Save Review Page"}
            </Text>
          </Pressable>
        </View>
      </View>

      {!!notice && (
        <Pressable onPress={() => setNotice("")} style={{ padding: 10, backgroundColor: c.well, borderRadius: 8, borderWidth: 1, borderColor: c.brass }}>
          <Text style={{ color: c.ink, fontSize: 13 }}>{notice}</Text>
        </Pressable>
      )}

      {/* Export, Print, Share & Privacy Strip */}
      <View
        style={{
          backgroundColor: c.paper,
          borderRadius: 10,
          borderWidth: 1,
          borderColor: c.line,
          padding: 11,
          flexDirection: "row",
          flexWrap: "wrap",
          gap: 8,
          alignItems: "center",
          justifyContent: "space-between",
        }}
      >
        <View style={{ flexDirection: "row", gap: 6, flexWrap: "wrap", alignItems: "center" }}>
          {Platform.OS === "web" && (
            <Pressable
              onPress={() =>
                void exportReviewPng({ book, token, doc, design, paperSize, hidePrivateDates })
                  .then(() => setNotice("Exported high-resolution PNG."))
                  .catch((e) => setNotice(e.message))
              }
              style={{ backgroundColor: c.well, paddingHorizontal: 10, paddingVertical: 7, borderRadius: 7 }}
            >
              <Text style={{ color: c.ink, fontSize: 12 }}>Export PNG</Text>
            </Pressable>
          )}
          <Pressable
            onPress={() =>
              void exportReviewPdf({ book, token, doc, design, paperSize, hidePrivateDates })
                .then(() => setNotice(`Exported printable ${paperSize} PDF.`))
                .catch((e) => setNotice(e.message))
            }
            style={{ backgroundColor: c.well, paddingHorizontal: 10, paddingVertical: 7, borderRadius: 7 }}
          >
            <Text style={{ color: c.ink, fontSize: 12 }}>Export PDF ({paperSize})</Text>
          </Pressable>
          <Pressable
            onPress={() =>
              void shareReviewTextOrNative(book, doc)
                .then(() => setNotice("Shared review."))
                .catch(() => {})
            }
            style={{ backgroundColor: c.well, paddingHorizontal: 10, paddingVertical: 7, borderRadius: 7 }}
          >
            <Text style={{ color: c.ink, fontSize: 12 }}>Share</Text>
          </Pressable>
          {Platform.OS === "web" && typeof window !== "undefined" && (
            <Pressable
              onPress={() => window.print()}
              style={{ backgroundColor: c.well, paddingHorizontal: 10, paddingVertical: 7, borderRadius: 7 }}
            >
              <Text style={{ color: c.ink, fontSize: 12 }}>Print</Text>
            </Pressable>
          )}
        </View>
        <View style={{ flexDirection: "row", gap: 6, alignItems: "center", flexWrap: "wrap" }}>
          {chip("A4", paperSize === "A4", () => setPaperSize("A4"))}
          {chip("Letter", paperSize === "LETTER", () => setPaperSize("LETTER"))}
          {chip(shareWithDearLife ? "Dear Life: sharing My Review on save" : "Share My Review with Dear Life on save", shareWithDearLife, () =>
            setShareWithDearLife(!shareWithDearLife),
          )}
          {chip(hidePrivateDates ? "Private Dates Hidden" : "Dates Visible", hidePrivateDates, () =>
            setHidePrivateDates(!hidePrivateDates),
          )}
        </View>
        {shareWithDearLife && (
          <Text style={{ color: c.body, fontSize: 12 }}>
            Check My Review for text copied from notes. Saving shares the visible section (up to 4,000 characters)
            when Reviews is enabled in Dear Life. Turn sharing off and save to remove the import.
          </Text>
        )}
      </View>

      {/* Main Split Workspace: Portrait Page Preview + Editor Controls */}
      <View style={{ flexDirection: wide ? "row" : "column", gap: 16, alignItems: "flex-start" }}>
        {/* Preview Pane */}
        <View style={{ flex: wide ? 1.15 : undefined, width: wide ? undefined : "100%", alignItems: "center", gap: 8 }}>
          <View style={{ flexDirection: "row", gap: 8, alignItems: "center" }}>
            <Pressable onPress={() => setPreviewScale((s) => Math.max(0.7, Number((s - 0.15).toFixed(2))))} style={{ paddingHorizontal: 9, paddingVertical: 5, backgroundColor: c.well, borderRadius: 6 }}>
              <Text style={{ color: c.ink }}>−</Text>
            </Pressable>
            <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>{Math.round(previewScale * 100)}%</Text>
            <Pressable onPress={() => setPreviewScale((s) => Math.min(1.4, Number((s + 0.15).toFixed(2))))} style={{ paddingHorizontal: 9, paddingVertical: 5, backgroundColor: c.well, borderRadius: 6 }}>
              <Text style={{ color: c.ink }}>+</Text>
            </Pressable>
          </View>
          <ScrollView horizontal showsHorizontalScrollIndicator={false}>
            <ReviewPageRenderer
              book={book}
              token={token}
              doc={doc}
              design={design}
              width={pageWidth}
              editable
              selectedDecorationId={selectedDecId}
              onSelectDecoration={(id) => {
                setSelectedDecId(id);
                setEditorTab("decor");
              }}
              onMoveDecoration={(id, x, y) => updateDecoration(id, { x, y })}
              onTapSection={(sid) => {
                setSelectedSection(sid);
                setEditorTab("content");
              }}
              hidePrivateDates={hidePrivateDates}
            />
          </ScrollView>
        </View>

        {/* Editor Pane */}
        <View
          style={{
            flex: wide ? 1 : undefined,
            width: wide ? undefined : "100%",
            backgroundColor: c.paper,
            borderRadius: 12,
            borderWidth: 1,
            borderColor: c.line,
            padding: 15,
            gap: 12,
          }}
        >
          <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 6 }}>
            {(
              [
                ["content", "Content"],
                ["design", "Design & Palette"],
                ["decor", "Illustrations"],
                ["ai", "Conversational AI"],
                ["versions", `Versions (${versions.length})`],
              ] as const
            ).map(([k, lbl]) => chip(lbl, editorTab === k, () => setEditorTab(k)))}
          </ScrollView>

          {editorTab === "content" && (
            <View style={{ gap: 10 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>SOURCE SCOPE (REREAD SUPPORT)</Text>
              <View style={{ flexDirection: "row", gap: 6, flexWrap: "wrap" }}>
                {(["CURRENT_SESSION", "ALL_HISTORY", "SELECTED_SESSIONS"] as const).map((sc) =>
                  chip(sc.replace("_", " "), scope === sc, () => {
                    setScope(sc);
                    const recomposed = composeGroundedReviewDocument({
                      book,
                      highlights,
                      annotations,
                      notes,
                      sessions,
                      scopeLabel: sc,
                    });
                    pushEdit(recomposed.document, design, `Scope: ${sc}`);
                  }),
                )}
              </View>

              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>PAGE HEADING</Text>
              <TextInput
                value={doc.titleHeading}
                onChangeText={(v) => updateDoc({ titleHeading: v }, "Edit heading")}
                style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 7, padding: 9, color: c.ink }}
              />

              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>
                STAR RATING ({doc.ratingStars ?? "Unrated"})
              </Text>
              <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 5 }}>
                {chip("Unrated", doc.ratingStars == null, () => updateDoc({ ratingStars: null }))}
                {[1, 2, 3, 3.5, 4, 4.5, 5].map((r) =>
                  chip(`${r} ★`, doc.ratingStars === r, () => updateDoc({ ratingStars: r })),
                )}
              </View>

              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>RECOMMENDATION VERDICT</Text>
              <TextInput
                value={doc.recommendationVerdict}
                onChangeText={(v) => updateDoc({ recommendationVerdict: v }, "Edit verdict")}
                placeholder="e.g. Must-read for fantasy lovers"
                placeholderTextColor={c.meta}
                style={{ backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 7, padding: 9, color: c.ink }}
              />

              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>
                FEATURED QUOTATION (FROM YOUR HIGHLIGHTS)
              </Text>
              {highlights.length > 0 && (
                <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 6 }}>
                  {highlights.slice(0, 8).map((h) =>
                    chip(`“${h.selected_text.slice(0, 24)}…”`, doc.featuredQuote?.sourceEntryId === h.id, () =>
                      updateDoc(
                        {
                          featuredQuote: {
                            text: h.selected_text,
                            sourceLocation: h.chapter_title || (h.page_number ? `Page ${h.page_number}` : "Highlight"),
                            sourceEntryId: h.id,
                          },
                        },
                        "Replace featured quote",
                      ),
                    ),
                  )}
                </ScrollView>
              )}

              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>EDIT SECTIONS</Text>
              <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 6 }}>
                {doc.sectionOrder.map((sid) =>
                  chip(doc.sections[sid].heading, selectedSection === sid, () => setSelectedSection(sid)),
                )}
              </ScrollView>

              {doc.sections[selectedSection] && (
                <View style={{ padding: 10, backgroundColor: c.well, borderRadius: 9, gap: 8 }}>
                  <View style={{ flexDirection: "row", gap: 6, flexWrap: "wrap" }}>
                    {chip(
                      doc.sections[selectedSection].visible ? "Visible" : "Hidden",
                      doc.sections[selectedSection].visible,
                      () =>
                        updateSection(selectedSection, {
                          visible: !doc.sections[selectedSection].visible,
                        }),
                    )}
                    {chip("Move Up", false, () => moveSectionOrder(selectedSection, -1))}
                    {chip("Move Down", false, () => moveSectionOrder(selectedSection, 1))}
                  </View>
                  <TextInput
                    value={doc.sections[selectedSection].heading}
                    onChangeText={(v) => updateSection(selectedSection, { heading: v })}
                    style={{ backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, borderRadius: 7, padding: 9, color: c.ink }}
                  />
                  <TextInput
                    multiline
                    value={doc.sections[selectedSection].body}
                    onChangeText={(v) => updateSection(selectedSection, { body: v })}
                    style={{ minHeight: 110, backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, borderRadius: 7, padding: 9, color: c.ink }}
                  />
                </View>
              )}
            </View>
          )}

          {editorTab === "design" && (
            <View style={{ gap: 10 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>VISUAL PALETTE THEMES</Text>
              <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 6 }}>
                {PALETTE_PRESETS.map((p) =>
                  chip(p.name, design.themeName === p.name, () =>
                    updateDesign({ themeName: p.name, palette: p.palette, paperTexture: p.texture }, `Theme: ${p.name}`),
                  ),
                )}
              </View>

              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>LAYOUT TEMPLATE & PAPER TEXTURE</Text>
              <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 6 }}>
                {(["two_column_editorial", "classic_scrapbook", "minimal_archival"] as const).map((t) =>
                  chip(t.replaceAll("_", " "), design.template === t, () => updateDesign({ template: t })),
                )}
                {(["aged_parchment", "notebook_ruled", "linen_cream", "midnight_vellum"] as const).map((pt) =>
                  chip(pt.replaceAll("_", " "), design.paperTexture === pt, () => updateDesign({ paperTexture: pt })),
                )}
              </View>

              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>COVER PRESENTATION & RATING PLACEMENT</Text>
              <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 6 }}>
                {(["3d_angled", "flat_framed", "ribbon_pinned"] as const).map((cp) =>
                  chip(cp.replaceAll("_", " "), design.coverPresentation === cp, () => updateDesign({ coverPresentation: cp })),
                )}
                {(["beside_cover", "below_cover", "header"] as const).map((rp) =>
                  chip(`Rating: ${rp.replace("_", " ")}`, design.ratingPlacement === rp, () =>
                    updateDesign({ ratingPlacement: rp }),
                  ),
                )}
              </View>

              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>COVER SCALE</Text>
              <View style={{ flexDirection: "row", gap: 6 }}>
                {[0.85, 1, 1.2].map((sc) =>
                  chip(`${Math.round(sc * 100)}%`, design.coverScale === sc, () => updateDesign({ coverScale: sc })),
                )}
              </View>

              <Pressable
                onPress={() => {
                  const reset = synthesizeBookReviewDesign(book, { highlights, notes });
                  updateDesign(reset, "Reset to adaptive book theme");
                }}
                style={{ alignSelf: "flex-start", paddingHorizontal: 11, paddingVertical: 8, backgroundColor: c.well, borderRadius: 8 }}
              >
                <Text style={{ color: c.accent, fontSize: 12 }}>Reset to Adaptive Book Design</Text>
              </Pressable>
            </View>
          )}

          {editorTab === "decor" && (
            <View style={{ gap: 10 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>
                ADD DECORATIVE ILLUSTRATIONS (DRAG DIRECTLY ON PAGE)
              </Text>
              <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 6 }}>
                {MOTIFS.map((m) =>
                  chip(`+ ${m.replaceAll("_", " ")}`, false, () => addDecoration(m)),
                )}
              </View>
              {selectedDec && (
                <View style={{ padding: 10, backgroundColor: c.well, borderRadius: 8, gap: 6 }}>
                  <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.ink }}>
                    SELECTED: {selectedDec.motif} ({selectedDec.x}%, {selectedDec.y}%) · Scale {selectedDec.scale}
                  </Text>
                  <View style={{ flexDirection: "row", gap: 6, flexWrap: "wrap" }}>
                    {chip("Scale −", false, () => updateDecoration(selectedDec.id, { scale: Math.max(0.5, Number((selectedDec.scale - 0.15).toFixed(2))) }))}
                    {chip("Scale +", false, () => updateDecoration(selectedDec.id, { scale: Math.min(2, Number((selectedDec.scale + 0.15).toFixed(2))) }))}
                    {chip("Rotate −15°", false, () => updateDecoration(selectedDec.id, { rotation: selectedDec.rotation - 15 }))}
                    {chip("Rotate +15°", false, () => updateDecoration(selectedDec.id, { rotation: selectedDec.rotation + 15 }))}
                    <Pressable
                      onPress={() =>
                        updateDesign({
                          decorations: design.decorations.filter((d) => d.id !== selectedDec.id),
                        })
                      }
                      style={{ backgroundColor: "#7A2E2422", paddingHorizontal: 10, paddingVertical: 7, borderRadius: 7 }}
                    >
                      <Text style={{ color: c.accent, fontSize: 12 }}>Remove</Text>
                    </Pressable>
                  </View>
                </View>
              )}
            </View>
          )}

          {editorTab === "ai" && (
            <View style={{ gap: 10 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>
                CONVERSATIONAL AI REVIEW EDITOR
              </Text>
              {!aiConsentGranted && (
                <View style={{ padding: 10, backgroundColor: c.well, borderRadius: 8, borderWidth: 1, borderColor: c.brass, gap: 6 }}>
                  <Text style={{ color: c.ink, fontSize: 13 }}>
                    Grant permission to send this review draft and edit instructions to the configured backend AI provider.
                  </Text>
                  <Pressable onPress={onGrantAiConsent} style={{ alignSelf: "flex-start", backgroundColor: c.accent, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 7 }}>
                    <Text style={{ color: "#fffaf1", fontSize: 12 }}>Allow AI Review Editing</Text>
                  </Pressable>
                </View>
              )}
              <TextInput
                multiline
                value={aiInstruction}
                onChangeText={setAiInstruction}
                placeholder='e.g. "Make the page more vintage", "Use darker colours", "Move the rating below the book", "Make my final thought more reflective"'
                placeholderTextColor={c.meta}
                style={{ minHeight: 80, backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 8, padding: 10, color: c.ink }}
              />
              <Pressable
                disabled={busy || !aiInstruction.trim()}
                onPress={() => void requestAiEdit()}
                style={{ alignSelf: "flex-start", backgroundColor: c.accent, paddingHorizontal: 14, paddingVertical: 10, borderRadius: 8, opacity: busy || !aiInstruction.trim() ? 0.55 : 1 }}
              >
                <Text style={{ color: "#fffaf1", fontWeight: "600" }}>Preview AI Refinement</Text>
              </Pressable>

              {pendingAiPatch && (
                <View style={{ padding: 11, backgroundColor: c.well, borderRadius: 9, borderWidth: 1, borderColor: c.green, gap: 8 }}>
                  <Text style={{ fontFamily: "Title", fontSize: 16, color: c.ink }}>Proposed Update Ready</Text>
                  <Text style={{ color: c.body, fontSize: 13 }}>{pendingAiPatch.summary}</Text>
                  <View style={{ flexDirection: "row", gap: 8 }}>
                    <Pressable
                      onPress={() => {
                        pushEdit(pendingAiPatch.doc, pendingAiPatch.design, `AI: ${pendingAiPatch.summary}`);
                        setPendingAiPatch(null);
                      }}
                      style={{ backgroundColor: c.green, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 7 }}
                    >
                      <Text style={{ color: "#fff" }}>Accept Changes</Text>
                    </Pressable>
                    <Pressable onPress={() => setPendingAiPatch(null)} style={{ backgroundColor: c.paper, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 7 }}>
                      <Text style={{ color: c.ink }}>Reject</Text>
                    </Pressable>
                  </View>
                </View>
              )}
            </View>
          )}

          {editorTab === "versions" && (
            <View style={{ gap: 8 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>
                SAVED REVISION HISTORY & REREAD COMPARISON
              </Text>
              {versions.map((v) => (
                <View key={v.id} style={{ padding: 10, backgroundColor: c.well, borderRadius: 8, gap: 4 }}>
                  <Text style={{ fontFamily: "Title", fontSize: 16, color: c.ink }}>
                    Version {v.version} · {v.edited_by}
                  </Text>
                  <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
                    {v.change_summary || "Revision"} · {v.created_at.slice(0, 10)}
                  </Text>
                  <Pressable
                    onPress={() => void restoreVersion(v.version)}
                    style={{ alignSelf: "flex-start", backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, paddingHorizontal: 10, paddingVertical: 6, borderRadius: 6 }}
                  >
                    <Text style={{ color: c.ink, fontSize: 12 }}>Restore v{v.version}</Text>
                  </Pressable>
                </View>
              ))}
              {allBookReviews.length > 1 && (
                <View style={{ gap: 6, marginTop: 8 }}>
                  <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>COMPARE WITH ANOTHER READING PASS</Text>
                  {allBookReviews
                    .filter((r) => r.id !== record?.id)
                    .map((r) =>
                      chip(`${r.title_heading} (${r.created_at.slice(0, 10)})`, compareReview?.id === r.id, () =>
                        setCompareReview(compareReview?.id === r.id ? null : r),
                      ),
                    )}
                </View>
              )}
              {compareReview && (
                <View style={{ padding: 10, backgroundColor: c.well, borderRadius: 8, borderWidth: 1, borderColor: c.brass }}>
                  <Text style={{ fontFamily: "Title", fontSize: 16, color: c.ink }}>
                    Comparison: {compareReview.created_at.slice(0, 10)} ({compareReview.rating_stars ?? "Unrated"} ★)
                  </Text>
                  <Text style={{ color: c.body, fontSize: 12, marginTop: 4 }}>
                    {(JSON.parse(compareReview.document_json) as IllustratedReviewDocument).sections.myReview?.body || "No text"}
                  </Text>
                </View>
              )}
            </View>
          )}
        </View>
      </View>

      {/* Fullscreen Preview Modal */}
      <Modal visible={fullscreen} transparent animationType="fade" onRequestClose={() => setFullscreen(false)}>
        <View style={{ flex: 1, backgroundColor: "#18120FEE", padding: 16, gap: 10 }}>
          <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center" }}>
            <Text style={{ color: "#F3ECE1", fontFamily: "Title", fontSize: 20 }}>Full-Screen Scrapbook Preview</Text>
            <Pressable onPress={() => setFullscreen(false)} style={{ paddingHorizontal: 12, paddingVertical: 7, backgroundColor: "#3A2C24", borderRadius: 8 }}>
              <Text style={{ color: "#F3ECE1" }}>Close</Text>
            </Pressable>
          </View>
          <ScrollView contentContainerStyle={{ alignItems: "center", paddingBottom: 30 }}>
            <ReviewPageRenderer
              book={book}
              token={token}
              doc={doc}
              design={design}
              width={Math.min(720, width - 32)}
              hidePrivateDates={hidePrivateDates}
            />
          </ScrollView>
        </View>
      </Modal>
    </View>
  );
}
