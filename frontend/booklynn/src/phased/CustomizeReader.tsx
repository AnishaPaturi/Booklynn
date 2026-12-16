import React, { useEffect, useState } from "react";
import {
  Pressable,
  ScrollView,
  Text,
  TextInput,
  View,
} from "react-native";
import Slider from "@react-native-community/slider";
import { palette } from "../model";
import type { Book } from "../library/model";
import type { Figure } from "../library/rig";
import {
  DEFAULT_READER_PREFERENCES,
  ENVIRONMENT_PRESETS,
  HIGHLIGHT_SWATCHES,
  PAPER_THEMES,
  READING_PRESETS,
  getContrastRatio,
  resolveFontFamily,
  resolvePaperColors,
} from "./defaults";
import { ambientAudio } from "./ambientAudio";
import type {
  AmbientSoundId,
  DeskObject,
  EnvironmentPresetId,
  HighlightColorKey,
  PaperThemeId,
  ReaderPreferences,
} from "./types";

type TabId = "typography" | "paper" | "environment" | "audio" | "presets";

type Props = {
  dark: boolean;
  prefs: ReaderPreferences;
  activeBook?: Book;
  hasBookOverride: boolean;
  phaseCFigure?: Figure;
  onSaveGlobal: (next: ReaderPreferences) => Promise<void>;
  onSaveForBook?: (bookId: string, next: ReaderPreferences) => Promise<void>;
  onClearBookOverride?: (bookId: string) => Promise<void>;
  onBack: () => void;
};

const CUSTOM_BG_SWATCHES = ["#FFFFFF", "#F8F2E4", "#EFE3CA", "#E9EFE8", "#1E1612", "#070605"];
const CUSTOM_INK_SWATCHES = ["#241812", "#35251B", "#1E2B22", "#E6DDD0", "#F3ECE1"];
const DESK_COLORS = ["#5C3A21", "#3A1E18", "#8C5A37", "#4A2E1B", "#C8B89E", "#4A4E54"];

export function CustomizeReader({
  dark,
  prefs,
  activeBook,
  hasBookOverride,
  phaseCFigure,
  onSaveGlobal,
  onSaveForBook,
  onClearBookOverride,
  onBack,
}: Props) {
  const c = palette(dark);
  const [tab, setTab] = useState<TabId>("typography");
  const [history, setHistory] = useState<ReaderPreferences[]>([prefs]);
  const [histIdx, setHistIdx] = useState(0);
  const [scope, setScope] = useState<"global" | "book">(
    activeBook && hasBookOverride ? "book" : "global",
  );
  const [saving, setSaving] = useState(false);
  const [notice, setNotice] = useState("");
  const [audioState, setAudioState] = useState(ambientAudio.getState());
  const [selectedObjId, setSelectedObjId] = useState<string>(
    prefs.deskObjects[0]?.id || "",
  );

  useEffect(() => ambientAudio.subscribe(() => setAudioState(ambientAudio.getState())), []);

  const draft = history[histIdx] || prefs;
  const paper = resolvePaperColors(draft);
  const contrast = getContrastRatio(paper.bg, paper.text);

  function pushDraft(patch: Partial<ReaderPreferences>) {
    const next = { ...draft, ...patch };
    const trimmed = history.slice(0, histIdx + 1);
    const updated = [...trimmed.slice(-29), next];
    setHistory(updated);
    setHistIdx(updated.length - 1);
  }

  function undo() {
    if (histIdx > 0) setHistIdx(histIdx - 1);
  }
  function redo() {
    if (histIdx + 1 < history.length) setHistIdx(histIdx + 1);
  }

  async function saveChanges() {
    setSaving(true);
    setNotice("");
    try {
      if (scope === "book" && activeBook && onSaveForBook) {
        await onSaveForBook(activeBook.id, draft);
        setNotice(`Saved reader overrides for “${activeBook.title}”.`);
      } else {
        await onSaveGlobal(draft);
        setNotice("Saved global reader & environment preferences.");
      }
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not save preferences.");
    } finally {
      setSaving(false);
    }
  }

  function chip(label: string, on: boolean, onPress: () => void) {
    return (
      <Pressable
        key={label}
        accessibilityRole="button"
        accessibilityState={{ selected: on }}
        onPress={onPress}
        style={{
          paddingHorizontal: 11,
          paddingVertical: 8,
          borderRadius: 8,
          backgroundColor: on ? c.accent : c.well,
          borderWidth: 1,
          borderColor: on ? c.accent : c.line,
        }}
      >
        <Text style={{ color: on ? "#fffaf1" : c.ink, fontFamily: "Body", fontSize: 13 }}>
          {label}
        </Text>
      </Pressable>
    );
  }

  const cardStyle = {
    backgroundColor: c.paper,
    borderRadius: 12,
    borderWidth: 1,
    borderColor: c.line,
    padding: 15,
    gap: 11,
  };

  const selectedObj = draft.deskObjects.find((o) => o.id === selectedObjId);

  function updateObj(id: string, patch: Partial<DeskObject>) {
    const nextObjs = draft.deskObjects.map((o) => {
      if (o.id !== id) return o;
      const merged = { ...o, ...patch };
      // Prevent placing objects inside the center book zone
      if (Math.abs(merged.x) < 1.15 && Math.abs(merged.z) < 0.85) {
        merged.x = merged.x >= 0 ? 1.25 : -1.25;
      }
      return merged;
    });
    pushDraft({ deskObjects: nextObjs, environmentPreset: "custom" });
  }

  function addDeskObject(kind: DeskObject["kind"], label: string) {
    const id = `${kind}-${Date.now()}`;
    const next: DeskObject = {
      id,
      kind,
      label,
      x: draft.deskObjects.length % 2 === 0 ? -1.42 : 1.42,
      z: -0.4 + (draft.deskObjects.length % 3) * 0.35,
      scale: 1,
      rotation: 0,
    };
    pushDraft({ deskObjects: [...draft.deskObjects, next], environmentPreset: "custom" });
    setSelectedObjId(id);
  }

  return (
    <View style={{ gap: 14 }}>
      {/* Header */}
      <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 10 }}>
        <View>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            SCREEN 27 · READER & ENVIRONMENT STUDIO
          </Text>
          <Text style={{ fontFamily: "Title", fontSize: 28, color: c.ink }}>
            Customize Reading Experience
          </Text>
        </View>
        <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
          <Pressable
            disabled={histIdx === 0}
            onPress={undo}
            style={{ paddingHorizontal: 11, paddingVertical: 8, backgroundColor: c.well, borderRadius: 8, opacity: histIdx === 0 ? 0.4 : 1 }}
          >
            <Text style={{ color: c.ink, fontSize: 13 }}>Undo</Text>
          </Pressable>
          <Pressable
            disabled={histIdx >= history.length - 1}
            onPress={redo}
            style={{ paddingHorizontal: 11, paddingVertical: 8, backgroundColor: c.well, borderRadius: 8, opacity: histIdx >= history.length - 1 ? 0.4 : 1 }}
          >
            <Text style={{ color: c.ink, fontSize: 13 }}>Redo</Text>
          </Pressable>
          <Pressable
            disabled={saving}
            onPress={() => void saveChanges()}
            style={{ paddingHorizontal: 14, paddingVertical: 9, backgroundColor: c.accent, borderRadius: 8 }}
          >
            <Text style={{ color: "#fffaf1", fontSize: 13, fontWeight: "600" }}>
              {saving ? "Saving…" : "Save Preferences"}
            </Text>
          </Pressable>
          <Pressable
            onPress={onBack}
            style={{ paddingHorizontal: 12, paddingVertical: 9, backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, borderRadius: 8 }}
          >
            <Text style={{ color: c.ink, fontSize: 13 }}>Done</Text>
          </Pressable>
        </View>
      </View>

      {!!notice && (
        <View style={{ padding: 10, backgroundColor: c.well, borderRadius: 8, borderWidth: 1, borderColor: c.green }}>
          <Text style={{ color: c.ink, fontSize: 13 }}>{notice}</Text>
        </View>
      )}

      {/* Live Preview */}
      <View
        style={{
          backgroundColor: paper.bg,
          borderRadius: 12,
          borderWidth: 2,
          borderColor: draft.deskColor || paper.border,
          padding: draft.pageMargins,
          gap: draft.paragraphSpacing,
        }}
      >
        <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center" }}>
          <Text style={{ fontFamily: "Mono", fontSize: 10, color: paper.meta }}>
            LIVE PREVIEW · {paper.name.toUpperCase()} · CONTRAST {contrast}:1 {contrast >= 4.5 ? "(AA)" : "(LOW)"}
          </Text>
          <Text style={{ fontFamily: "Mono", fontSize: 10, color: paper.meta }}>
            {draft.fontFamily} · {draft.fontSize}px
          </Text>
        </View>
        <Text
          style={{
            fontFamily: resolveFontFamily(draft.fontFamily),
            fontSize: draft.fontSize,
            fontWeight: draft.fontWeight,
            lineHeight: draft.fontSize * draft.lineSpacing,
            letterSpacing: draft.letterSpacing,
            textAlign: draft.textAlign,
            color: paper.text,
          }}
        >
          {draft.paragraphIndent ? "    " : ""}
          In the hush of evening, the lamp cast a warm pool of brass light across open cream pages, turning every margin note into a memory kept for years to come.
        </Text>
      </View>

      {/* Tabs */}
      <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 8 }}>
        {(
          [
            ["typography", "Typography"],
            ["paper", "Paper Appearance"],
            ["environment", "3D Environment"],
            ["audio", "Ambient Audio"],
            ["presets", "Presets & Highlights"],
          ] as [TabId, string][]
        ).map(([id, label]) => chip(label, tab === id, () => setTab(id)))}
      </ScrollView>

      {tab === "typography" && (
        <View style={cardStyle}>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>FONT FAMILY</Text>
          <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 8 }}>
            {(
              ["Newsreader", "EB Garamond", "Lora", "Literata", "Inter", "OpenDyslexic"] as ReaderPreferences["fontFamily"][]
            ).map((f) => chip(f, draft.fontFamily === f, () => pushDraft({ fontFamily: f })))}
          </View>

          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            FONT SIZE · {draft.fontSize}px
          </Text>
          <Slider
            minimumValue={14}
            maximumValue={30}
            step={1}
            value={draft.fontSize}
            onValueChange={(v) => pushDraft({ fontSize: v })}
            minimumTrackTintColor={c.accent}
            thumbTintColor={c.brass}
          />

          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>FONT WEIGHT</Text>
          <View style={{ flexDirection: "row", gap: 8 }}>
            {(["400", "500", "600"] as const).map((w) =>
              chip(w === "400" ? "Regular" : w === "500" ? "Medium" : "Semibold", draft.fontWeight === w, () =>
                pushDraft({ fontWeight: w }),
              ),
            )}
          </View>

          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            LINE SPACING · {draft.lineSpacing.toFixed(2)}
          </Text>
          <Slider
            minimumValue={1.2}
            maximumValue={2.1}
            step={0.05}
            value={draft.lineSpacing}
            onValueChange={(v) => pushDraft({ lineSpacing: Number(v.toFixed(2)) })}
            minimumTrackTintColor={c.accent}
            thumbTintColor={c.brass}
          />

          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            LETTER SPACING · {draft.letterSpacing.toFixed(1)}px
          </Text>
          <Slider
            minimumValue={-0.5}
            maximumValue={2.5}
            step={0.25}
            value={draft.letterSpacing}
            onValueChange={(v) => pushDraft({ letterSpacing: Number(v.toFixed(2)) })}
            minimumTrackTintColor={c.accent}
            thumbTintColor={c.brass}
          />

          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            PARAGRAPH SPACING · {draft.paragraphSpacing}px · MARGINS · {draft.pageMargins}px
          </Text>
          <Slider
            minimumValue={6}
            maximumValue={28}
            step={2}
            value={draft.paragraphSpacing}
            onValueChange={(v) => pushDraft({ paragraphSpacing: v })}
            minimumTrackTintColor={c.accent}
            thumbTintColor={c.brass}
          />
          <Slider
            minimumValue={12}
            maximumValue={48}
            step={2}
            value={draft.pageMargins}
            onValueChange={(v) => pushDraft({ pageMargins: v })}
            minimumTrackTintColor={c.accent}
            thumbTintColor={c.brass}
          />

          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>ALIGNMENT, LAYOUT & DIRECTION</Text>
          <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 8 }}>
            {chip("Align Left", draft.textAlign === "left", () => pushDraft({ textAlign: "left" }))}
            {chip("Justify", draft.textAlign === "justify", () => pushDraft({ textAlign: "justify" }))}
            {chip(draft.paragraphIndent ? "Indent: On" : "Indent: Off", draft.paragraphIndent, () =>
              pushDraft({ paragraphIndent: !draft.paragraphIndent }),
            )}
            {chip(draft.publisherStyles ? "Publisher Styles: On" : "Publisher Styles: Off", draft.publisherStyles, () =>
              pushDraft({ publisherStyles: !draft.publisherStyles }),
            )}
          </View>
          <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 8 }}>
            {(["auto", "single", "double", "scroll"] as const).map((lm) =>
              chip(`Layout: ${lm}`, draft.layoutMode === lm, () => pushDraft({ layoutMode: lm })),
            )}
            {(["auto", "ltr", "rtl"] as const).map((dir) =>
              chip(`Dir: ${dir.toUpperCase()}`, draft.readingDirection === dir, () =>
                pushDraft({ readingDirection: dir }),
              ),
            )}
          </View>
        </View>
      )}

      {tab === "paper" && (
        <View style={cardStyle}>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            INDEPENDENT READING PAPER APPEARANCE
          </Text>
          <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 8 }}>
            {(Object.keys(PAPER_THEMES) as PaperThemeId[]).map((tid) => (
              <Pressable
                key={tid}
                onPress={() => pushDraft({ paperTheme: tid })}
                style={{
                  padding: 10,
                  borderRadius: 9,
                  backgroundColor: PAPER_THEMES[tid].bg,
                  borderWidth: 2,
                  borderColor: draft.paperTheme === tid ? c.brass : PAPER_THEMES[tid].border,
                  minWidth: 115,
                }}
              >
                <Text style={{ color: PAPER_THEMES[tid].text, fontFamily: "Title", fontSize: 15 }}>
                  {PAPER_THEMES[tid].name}
                </Text>
              </Pressable>
            ))}
          </View>

          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            PAPER TEXTURE INTENSITY · {draft.paperTextureIntensity}%
          </Text>
          <Slider
            minimumValue={0}
            maximumValue={100}
            step={5}
            value={draft.paperTextureIntensity}
            onValueChange={(v) => pushDraft({ paperTextureIntensity: v })}
            minimumTrackTintColor={c.accent}
            thumbTintColor={c.brass}
          />

          {draft.paperTheme === "custom" && (
            <View style={{ gap: 8 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>CUSTOM BACKGROUND</Text>
              <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
                {CUSTOM_BG_SWATCHES.map((hex) => (
                  <Pressable
                    key={hex}
                    onPress={() => pushDraft({ customBgColor: hex })}
                    style={{
                      width: 34,
                      height: 34,
                      borderRadius: 17,
                      backgroundColor: hex,
                      borderWidth: 2,
                      borderColor: draft.customBgColor === hex ? c.brass : c.line,
                    }}
                  />
                ))}
              </View>
              <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>CUSTOM TEXT COLOUR</Text>
              <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
                {CUSTOM_INK_SWATCHES.map((hex) => (
                  <Pressable
                    key={hex}
                    onPress={() => pushDraft({ customTextColor: hex })}
                    style={{
                      width: 34,
                      height: 34,
                      borderRadius: 17,
                      backgroundColor: hex,
                      borderWidth: 2,
                      borderColor: draft.customTextColor === hex ? c.brass : c.line,
                    }}
                  />
                ))}
              </View>
            </View>
          )}
        </View>
      )}

      {tab === "environment" && (
        <View style={cardStyle}>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            3D IMMERSIVE ENVIRONMENT PRESETS
          </Text>
          <View style={{ gap: 8 }}>
            {(Object.keys(ENVIRONMENT_PRESETS) as Exclude<EnvironmentPresetId, "custom">[]).map((pid) => {
              const p = ENVIRONMENT_PRESETS[pid];
              return (
                <Pressable
                  key={pid}
                  onPress={() =>
                    pushDraft({
                      environmentPreset: pid,
                      deskMaterial: p.deskMaterial,
                      deskColor: p.deskColor,
                      lampStyle: p.lampStyle,
                      lightIntensity: p.lightIntensity,
                      lightTemperature: p.lightTemperature,
                      ambientIntensity: p.ambientIntensity,
                      paperTheme: p.paperTheme,
                      deskObjects: p.objects,
                    })
                  }
                  style={{
                    padding: 11,
                    borderRadius: 9,
                    backgroundColor: draft.environmentPreset === pid ? c.well : c.paper,
                    borderWidth: 1,
                    borderColor: draft.environmentPreset === pid ? c.brass : c.line,
                  }}
                >
                  <Text style={{ fontFamily: "Title", fontSize: 17, color: c.ink }}>{p.name}</Text>
                  <Text style={{ fontFamily: "Body", fontSize: 12, color: c.meta }}>{p.subtitle}</Text>
                </Pressable>
              );
            })}
          </View>

          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>DESK MATERIAL & COLOUR</Text>
          <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 8 }}>
            {(["walnut", "mahogany", "oak", "linen", "stone"] as const).map((mat) =>
              chip(mat, draft.deskMaterial === mat, () => pushDraft({ deskMaterial: mat, environmentPreset: "custom" })),
            )}
          </View>
          <View style={{ flexDirection: "row", gap: 8 }}>
            {DESK_COLORS.map((hex) => (
              <Pressable
                key={hex}
                onPress={() => pushDraft({ deskColor: hex, environmentPreset: "custom" })}
                style={{
                  width: 32,
                  height: 32,
                  borderRadius: 16,
                  backgroundColor: hex,
                  borderWidth: 2,
                  borderColor: draft.deskColor === hex ? c.brass : c.line,
                }}
              />
            ))}
          </View>

          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            LIGHTING · INTENSITY {draft.lightIntensity}% · TEMP {draft.lightTemperature}K · AMBIENT {draft.ambientIntensity}%
          </Text>
          <Slider minimumValue={0} maximumValue={100} step={5} value={draft.lightIntensity} onValueChange={(v) => pushDraft({ lightIntensity: v })} minimumTrackTintColor={c.accent} thumbTintColor={c.brass} />
          <Slider minimumValue={2400} maximumValue={6500} step={100} value={draft.lightTemperature} onValueChange={(v) => pushDraft({ lightTemperature: v })} minimumTrackTintColor={c.brass} thumbTintColor={c.accent} />
          <Slider minimumValue={10} maximumValue={100} step={5} value={draft.ambientIntensity} onValueChange={(v) => pushDraft({ ambientIntensity: v })} minimumTrackTintColor={c.green} thumbTintColor={c.brass} />

          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            CAMERA ANGLE ({draft.cameraAngle}°) · BOOK TILT ({draft.bookTilt}°)
          </Text>
          <Slider minimumValue={-25} maximumValue={25} step={1} value={draft.cameraAngle} onValueChange={(v) => pushDraft({ cameraAngle: v })} minimumTrackTintColor={c.accent} thumbTintColor={c.brass} />
          <Slider minimumValue={-12} maximumValue={24} step={1} value={draft.bookTilt} onValueChange={(v) => pushDraft({ bookTilt: v })} minimumTrackTintColor={c.accent} thumbTintColor={c.brass} />

          <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 8 }}>
            {chip(draft.usePhaseCFigurine ? "Phase C Figurine: Shown" : "Phase C Figurine: Hidden", draft.usePhaseCFigurine, () =>
              pushDraft({ usePhaseCFigurine: !draft.usePhaseCFigurine }),
            )}
            {chip(draft.distractionFreeEnv ? "Distraction-Free Env: On" : "Distraction-Free Env: Off", draft.distractionFreeEnv, () =>
              pushDraft({ distractionFreeEnv: !draft.distractionFreeEnv }),
            )}
            {chip(draft.skipOpeningAnimation ? "Skip Book Open: On" : "Skip Book Open: Off", draft.skipOpeningAnimation, () =>
              pushDraft({ skipOpeningAnimation: !draft.skipOpeningAnimation }),
            )}
            {chip(draft.pageTurnSound ? "Turn Sound: On" : "Turn Sound: Off", draft.pageTurnSound, () =>
              pushDraft({ pageTurnSound: !draft.pageTurnSound }),
            )}
            {chip(draft.hapticFeedback ? "Haptics: On" : "Haptics: Off", draft.hapticFeedback, () =>
              pushDraft({ hapticFeedback: !draft.hapticFeedback }),
            )}
            {(["low", "balanced", "high"] as const).map((q) =>
              chip(`Quality: ${q}`, draft.renderQuality === q, () => pushDraft({ renderQuality: q })),
            )}
          </View>

          {phaseCFigure && (
            <Text style={{ fontFamily: "Body", fontSize: 12, color: c.green }}>
              Reusing your Phase C literary figurine ({phaseCFigure.pose}, {phaseCFigure.outfit}, {phaseCFigure.material}) directly on your reading desk without regenerating assets.
            </Text>
          )}

          {/* Desk Objects Placement */}
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>DESK DECORATIONS & FIGURINE PLACEMENT</Text>
          <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 6 }}>
            {chip("+ Plant", false, () => addDeskObject("plant", "Reading Plant"))}
            {chip("+ Candle", false, () => addDeskObject("candle", "Brass Candle"))}
            {chip("+ Ornament", false, () => addDeskObject("ornament", "Antique Ornament"))}
            {chip("+ Companion", false, () => addDeskObject("companion", "Reading Companion"))}
            {chip("+ Figurine", false, () => addDeskObject("figurine", "Phase C Figurine"))}
          </View>
          <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 6 }}>
            {draft.deskObjects.map((o) =>
              chip(o.label, selectedObjId === o.id, () => setSelectedObjId(o.id)),
            )}
          </View>
          {selectedObj && (
            <View style={{ padding: 10, backgroundColor: c.well, borderRadius: 8, gap: 6 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.ink }}>
                EDITING: {selectedObj.label} (X {selectedObj.x.toFixed(2)}, Z {selectedObj.z.toFixed(2)}, Scale {selectedObj.scale.toFixed(2)})
              </Text>
              <Slider minimumValue={-1.8} maximumValue={1.8} step={0.05} value={selectedObj.x} onValueChange={(v) => updateObj(selectedObj.id, { x: Number(v.toFixed(2)) })} minimumTrackTintColor={c.accent} thumbTintColor={c.brass} />
              <Slider minimumValue={-0.85} maximumValue={0.85} step={0.05} value={selectedObj.z} onValueChange={(v) => updateObj(selectedObj.id, { z: Number(v.toFixed(2)) })} minimumTrackTintColor={c.accent} thumbTintColor={c.brass} />
              <Slider minimumValue={0.5} maximumValue={1.6} step={0.05} value={selectedObj.scale} onValueChange={(v) => updateObj(selectedObj.id, { scale: Number(v.toFixed(2)) })} minimumTrackTintColor={c.green} thumbTintColor={c.brass} />
              <Pressable
                onPress={() =>
                  pushDraft({ deskObjects: draft.deskObjects.filter((o) => o.id !== selectedObj.id) })
                }
                style={{ alignSelf: "flex-start", paddingHorizontal: 10, paddingVertical: 6, backgroundColor: "#7A2E2422", borderRadius: 6 }}
              >
                <Text style={{ color: c.accent, fontSize: 12 }}>Remove {selectedObj.label}</Text>
              </Pressable>
            </View>
          )}
        </View>
      )}

      {tab === "audio" && (
        <View style={cardStyle}>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            AMBIENT READING SOUNDSCAPE
          </Text>
          <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 8 }}>
            {(
              [
                ["silence", "Complete Silence"],
                ["rain", "Rain Against a Window"],
                ["fireplace", "Crackling Fireplace"],
                ["forest", "Forest Ambience"],
                ["wind", "Gentle Wind"],
                ["cafe", "Quiet Café Ambience"],
              ] as [AmbientSoundId, string][]
            ).map(([id, label]) =>
              chip(label, draft.ambientSound === id, () => {
                pushDraft({ ambientSound: id });
                ambientAudio.play(id, draft.ambientVolume);
              }),
            )}
          </View>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            VOLUME · {draft.ambientVolume}% · {audioState.paused ? "PAUSED" : audioState.sound.toUpperCase()}
          </Text>
          <Slider
            minimumValue={0}
            maximumValue={100}
            step={5}
            value={draft.ambientVolume}
            onValueChange={(v) => {
              pushDraft({ ambientVolume: v });
              ambientAudio.setVolume(v);
            }}
            minimumTrackTintColor={c.accent}
            thumbTintColor={c.brass}
          />
          <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
            {chip(audioState.paused ? "Resume Audio" : "Pause Audio", !audioState.paused && audioState.sound !== "silence", () =>
              audioState.paused ? ambientAudio.resume() : ambientAudio.pause(),
            )}
            {chip(
              draft.ambientDuckOnNarration ? "Duck on Phase E Narration: On" : "Duck on Narration: Off",
              draft.ambientDuckOnNarration,
              () => pushDraft({ ambientDuckOnNarration: !draft.ambientDuckOnNarration }),
            )}
          </View>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            SLEEP TIMER {audioState.sleepRemainingSec > 0 ? `(${Math.ceil(audioState.sleepRemainingSec / 60)} min left)` : ""}
          </Text>
          <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
            {[0, 15, 30, 45, 60].map((m) =>
              chip(m === 0 ? "Off" : `${m} min`, false, () => ambientAudio.setSleepTimer(m)),
            )}
          </View>
        </View>
      )}

      {tab === "presets" && (
        <View style={cardStyle}>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            READING PREFERENCE PRESETS
          </Text>
          <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 8 }}>
            {Object.keys(READING_PRESETS).map((name) =>
              chip(name, draft.activePresetName === name, () =>
                pushDraft(READING_PRESETS[name]),
              ),
            )}
          </View>

          {activeBook && (
            <View style={{ padding: 10, backgroundColor: c.well, borderRadius: 8, gap: 8 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
                CONFIGURATION SCOPE
              </Text>
              <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
                {chip("Global Defaults", scope === "global", () => setScope("global"))}
                {chip(`Override for “${activeBook.title}”`, scope === "book", () => setScope("book"))}
                {hasBookOverride && onClearBookOverride && (
                  <Pressable
                    onPress={() => void onClearBookOverride(activeBook.id)}
                    style={{ paddingHorizontal: 10, paddingVertical: 8, borderRadius: 8, backgroundColor: "#7A2E2422" }}
                  >
                    <Text style={{ color: c.accent, fontSize: 13 }}>Clear Book Override</Text>
                  </Pressable>
                )}
              </View>
            </View>
          )}

          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            CUSTOMIZABLE HIGHLIGHT COLOUR MEANINGS
          </Text>
          {(Object.keys(HIGHLIGHT_SWATCHES) as HighlightColorKey[]).map((key) => (
            <View key={key} style={{ flexDirection: "row", alignItems: "center", gap: 8 }}>
              <View
                style={{
                  width: 24,
                  height: 24,
                  borderRadius: 12,
                  backgroundColor: HIGHLIGHT_SWATCHES[key].hex,
                  borderWidth: 1,
                  borderColor: HIGHLIGHT_SWATCHES[key].border,
                }}
              />
              <Text style={{ width: 78, fontFamily: "Body", fontSize: 13, color: c.ink }}>
                {HIGHLIGHT_SWATCHES[key].name}
              </Text>
              <TextInput
                value={draft.highlightLabels[key]}
                onChangeText={(v) =>
                  pushDraft({
                    highlightLabels: { ...draft.highlightLabels, [key]: v },
                  })
                }
                style={{
                  flex: 1,
                  backgroundColor: c.well,
                  borderWidth: 1,
                  borderColor: c.line,
                  borderRadius: 7,
                  paddingHorizontal: 10,
                  paddingVertical: 7,
                  color: c.ink,
                  fontSize: 13,
                }}
              />
            </View>
          ))}

          <Pressable
            onPress={() => pushDraft(DEFAULT_READER_PREFERENCES)}
            style={{ alignSelf: "flex-start", paddingHorizontal: 12, paddingVertical: 9, backgroundColor: c.well, borderRadius: 8 }}
          >
            <Text style={{ color: c.accent, fontSize: 13 }}>Reset All to Booklynn Defaults</Text>
          </Pressable>
        </View>
      )}
    </View>
  );
}
