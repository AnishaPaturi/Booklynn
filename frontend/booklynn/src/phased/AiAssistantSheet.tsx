import React, { useRef, useState } from "react";
import {
  ActivityIndicator,
  Modal,
  Pressable,
  ScrollView,
  Text,
  TextInput,
  View,
} from "react-native";
import { randomUUID } from "expo-crypto";
import { api } from "../api";
import { palette } from "../model";

type Turn = {
  id: string;
  role: "user" | "assistant";
  content: string;
  provenance?: string;
  savedAsNote?: boolean;
};

type Props = {
  visible: boolean;
  dark: boolean;
  token: string;
  bookId: string;
  bookTitle: string;
  bookFileId?: string;
  boundaryChapter: number;
  boundaryPage: number;
  initialSelectedText?: string;
  consentGranted: boolean;
  onGrantConsent: () => void;
  onClose: () => void;
  onSavedNote: () => Promise<void>;
  documentPassword?: string;
};

const QUICK_PROMPTS = [
  "What does this passage mean?",
  "Explain this difficult word",
  "Summarize what I have read so far",
  "Remind me who this character is",
  "What happened in the previous chapter?",
  "Help me understand this scene",
  "Organize my reading notes",
  "Summarize my highlighted passages",
];

export function AiAssistantSheet({
  visible,
  dark,
  token,
  bookId,
  bookTitle,
  bookFileId,
  boundaryChapter,
  boundaryPage,
  initialSelectedText,
  consentGranted,
  onGrantConsent,
  onClose,
  onSavedNote,
  documentPassword,
}: Props) {
  const c = palette(dark);
  const [question, setQuestion] = useState(
    initialSelectedText ? "What does this passage mean?" : "",
  );
  const [turns, setTurns] = useState<Turn[]>([]);
  const [allowSpoilers, setAllowSpoilers] = useState(false);
  const [spoilerConfirmOpen, setSpoilerConfirmOpen] = useState(false);
  const [loading, setLoading] = useState(false);
  const [statusNotice, setStatusNotice] = useState("");
  const abortRef = useRef<AbortController | null>(null);

  async function ask(promptText?: string) {
    const q = (promptText ?? question).trim();
    if (!q || loading) return;
    if (!consentGranted) {
      setStatusNotice(
        "Grant permission below before transmitting reading excerpts or notes to the AI provider.",
      );
      return;
    }
    setStatusNotice("");
    const userTurn: Turn = { id: randomUUID(), role: "user", content: q };
    setTurns((old) => [...old, userTurn]);
    if (!promptText) setQuestion("");
    setLoading(true);
    abortRef.current?.abort();
    const ctrl = new AbortController();
    abortRef.current = ctrl;

    try {
      const res = await api<{
        status: string;
        available?: boolean;
        answer?: string;
        message?: string;
        provenance?: string;
      }>(
        "/ai/assist",
        token,
        {
          bookId,
          bookFileId: bookFileId || null,
          action: q,
          question: q,
          selectedText: initialSelectedText || null,
          boundaryChapter,
          boundaryPage,
          allowSpoilers,
          consentGranted,
          history: turns.slice(-6).map((t) => ({ role: t.role, content: t.content })),
        },
        ctrl.signal,
        false,
        undefined,
        documentPassword ? { "X-Document-Password": documentPassword } : undefined,
      );

      if (res.status === "COMPLETED" && res.answer) {
        setTurns((old) => [
          ...old,
          {
            id: randomUUID(),
            role: "assistant",
            content: res.answer!,
            provenance: res.provenance,
          },
        ]);
      } else {
        setStatusNotice(
          res.message ||
            `AI request status: ${res.status}. No fabricated response was generated.`,
        );
      }
    } catch (e) {
      if (ctrl.signal.aborted) {
        setStatusNotice("AI request cancelled.");
      } else {
        setStatusNotice(
          e instanceof Error ? e.message : "Could not reach AI reading assistant.",
        );
      }
    } finally {
      setLoading(false);
    }
  }

  async function saveAsNote(turn: Turn) {
    try {
      await api(`/journal/books/${bookId}/notes`, token, {
        title: `AI Reading Note · Ch ${boundaryChapter + 1}`,
        content: turn.content,
        noteCategory: "AI_ASSISTANCE",
        chapterIndex: boundaryChapter,
        isAiGenerated: true,
        clientId: randomUUID(),
      });
      setTurns((old) =>
        old.map((t) => (t.id === turn.id ? { ...t, savedAsNote: true } : t)),
      );
      await onSavedNote();
      setStatusNotice("Saved AI explanation as a clearly labeled note in your book Journal.");
    } catch (e) {
      setStatusNotice(e instanceof Error ? e.message : "Could not save note.");
    }
  }

  return (
    <Modal visible={visible} transparent animationType="slide" onRequestClose={onClose}>
      <View style={{ flex: 1, backgroundColor: "#00000088", justifyContent: "flex-end" }}>
        <View
          style={{
            backgroundColor: c.paper,
            borderTopLeftRadius: 18,
            borderTopRightRadius: 18,
            borderWidth: 1,
            borderColor: c.line,
            maxHeight: "88%",
            maxWidth: 680,
            width: "100%",
            alignSelf: "center",
            padding: 18,
            gap: 10,
          }}
        >
          <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center" }}>
            <View style={{ flex: 1 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
                AI READING ASSISTANT · {bookTitle}
              </Text>
              <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>
                Companion & Analysis
              </Text>
            </View>
            <Pressable accessibilityRole="button" onPress={onClose} style={{ padding: 8 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 16, color: c.meta }}>✕</Text>
            </Pressable>
          </View>

          {/* Spoiler Protection Banner */}
          <View
            style={{
              padding: 10,
              borderRadius: 9,
              backgroundColor: allowSpoilers ? "#7A2E2418" : c.well,
              borderWidth: 1,
              borderColor: allowSpoilers ? c.accent : c.green,
              flexDirection: "row",
              justifyContent: "space-between",
              alignItems: "center",
              gap: 8,
            }}
          >
            <View style={{ flex: 1 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 11, color: allowSpoilers ? c.accent : c.green }}>
                {allowSpoilers
                  ? "SPOILER GUARD DISABLED (FULL BOOK ACCESS)"
                  : `SPOILER PROTECTION ACTIVE · BOUNDARY CH ${boundaryChapter + 1} / PG ${boundaryPage}`}
              </Text>
              <Text style={{ fontFamily: "Body", fontSize: 12, color: c.body }}>
                {allowSpoilers
                  ? "Answers may reference later chapters."
                  : "Context retrieval is strictly restricted to your current reading boundary."}
              </Text>
            </View>
            <Pressable
              onPress={() => {
                if (!allowSpoilers) setSpoilerConfirmOpen(true);
                else setAllowSpoilers(false);
              }}
              style={{
                paddingHorizontal: 10,
                paddingVertical: 6,
                borderRadius: 7,
                backgroundColor: c.paper,
                borderWidth: 1,
                borderColor: c.line,
              }}
            >
              <Text style={{ color: c.ink, fontSize: 12 }}>
                {allowSpoilers ? "Re-enable Guard" : "Allow Spoilers"}
              </Text>
            </Pressable>
          </View>

          {spoilerConfirmOpen && (
            <View style={{ padding: 11, backgroundColor: c.well, borderRadius: 9, borderWidth: 1, borderColor: c.accent, gap: 8 }}>
              <Text style={{ color: c.accent, fontFamily: "Body", fontSize: 13 }}>
                Warning: Allowing spoilers permits the AI to inspect chapters beyond your current reading position. Proceed?
              </Text>
              <View style={{ flexDirection: "row", gap: 8 }}>
                <Pressable
                  onPress={() => {
                    setAllowSpoilers(true);
                    setSpoilerConfirmOpen(false);
                  }}
                  style={{ backgroundColor: c.accent, paddingHorizontal: 12, paddingVertical: 7, borderRadius: 7 }}
                >
                  <Text style={{ color: "#fff", fontSize: 12 }}>Yes, allow unrestricted discussion</Text>
                </Pressable>
                <Pressable
                  onPress={() => setSpoilerConfirmOpen(false)}
                  style={{ backgroundColor: c.paper, paddingHorizontal: 12, paddingVertical: 7, borderRadius: 7, borderWidth: 1, borderColor: c.line }}
                >
                  <Text style={{ color: c.ink, fontSize: 12 }}>Keep protected</Text>
                </Pressable>
              </View>
            </View>
          )}

          {!consentGranted && (
            <View style={{ padding: 11, backgroundColor: c.well, borderRadius: 9, borderWidth: 1, borderColor: c.brass, gap: 8 }}>
              <Text style={{ color: c.ink, fontFamily: "Body", fontSize: 13 }}>
                Privacy & AI Consent: Booklynn sends only the selected passage, bounded reading context up to your current page, and relevant notes to the configured server AI provider. No API keys are stored on your device.
              </Text>
              <Pressable
                accessibilityRole="button"
                onPress={onGrantConsent}
                style={{ alignSelf: "flex-start", backgroundColor: c.accent, paddingHorizontal: 13, paddingVertical: 8, borderRadius: 8 }}
              >
                <Text style={{ color: "#fffaf1", fontSize: 13 }}>Allow AI Reading Assistance</Text>
              </Pressable>
            </View>
          )}

          {!!initialSelectedText && (
            <View style={{ padding: 9, backgroundColor: c.well, borderLeftWidth: 3, borderLeftColor: c.brass, borderRadius: 6 }}>
              <Text numberOfLines={3} style={{ fontFamily: "Italic", fontSize: 13, color: c.body }}>
                “{initialSelectedText}”
              </Text>
            </View>
          )}

          <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 7, paddingVertical: 2 }}>
            {QUICK_PROMPTS.map((qp) => (
              <Pressable
                key={qp}
                disabled={loading}
                onPress={() => void ask(qp)}
                style={{
                  backgroundColor: c.well,
                  borderWidth: 1,
                  borderColor: c.line,
                  paddingHorizontal: 10,
                  paddingVertical: 7,
                  borderRadius: 16,
                }}
              >
                <Text style={{ color: c.ink, fontFamily: "Body", fontSize: 12 }}>{qp}</Text>
              </Pressable>
            ))}
          </ScrollView>

          <ScrollView style={{ maxHeight: 260 }} contentContainerStyle={{ gap: 10 }}>
            {turns.map((t) => (
              <View
                key={t.id}
                style={{
                  padding: 11,
                  borderRadius: 10,
                  backgroundColor: t.role === "user" ? c.accent : c.well,
                  alignSelf: t.role === "user" ? "flex-end" : "stretch",
                  gap: 6,
                }}
              >
                <Text style={{ color: t.role === "user" ? "#fffaf1" : c.ink, fontFamily: "Body", fontSize: 14, lineHeight: 20 }}>
                  {t.content}
                </Text>
                {!!t.provenance && (
                  <Text style={{ fontFamily: "Mono", fontSize: 10, color: c.meta }}>{t.provenance}</Text>
                )}
                {t.role === "assistant" && (
                  <Pressable
                    disabled={t.savedAsNote}
                    onPress={() => void saveAsNote(t)}
                    style={{
                      alignSelf: "flex-start",
                      paddingHorizontal: 10,
                      paddingVertical: 5,
                      borderRadius: 6,
                      backgroundColor: c.paper,
                      borderWidth: 1,
                      borderColor: c.line,
                    }}
                  >
                    <Text style={{ color: t.savedAsNote ? c.green : c.ink, fontSize: 12 }}>
                      {t.savedAsNote ? "✓ Saved as AI Note in Journal" : "Save as Personal Note"}
                    </Text>
                  </Pressable>
                )}
              </View>
            ))}
            {loading && (
              <View style={{ flexDirection: "row", alignItems: "center", gap: 10, padding: 8 }}>
                <ActivityIndicator color={c.brass} />
                <Text style={{ color: c.meta, fontSize: 13 }}>Consulting bounded context…</Text>
                <Pressable onPress={() => abortRef.current?.abort()}>
                  <Text style={{ color: c.accent, fontSize: 13 }}>Cancel</Text>
                </Pressable>
              </View>
            )}
          </ScrollView>

          {!!statusNotice && (
            <View style={{ padding: 10, backgroundColor: c.well, borderRadius: 8, borderWidth: 1, borderColor: c.line }}>
              <Text style={{ color: c.body, fontSize: 13 }}>{statusNotice}</Text>
            </View>
          )}

          <View style={{ flexDirection: "row", gap: 8, alignItems: "center" }}>
            <TextInput
              value={question}
              onChangeText={setQuestion}
              placeholder="Ask about a passage, character, or word…"
              placeholderTextColor={c.meta}
              editable={!loading}
              onSubmitEditing={() => void ask()}
              style={{
                flex: 1,
                backgroundColor: c.well,
                borderWidth: 1,
                borderColor: c.line,
                borderRadius: 10,
                paddingHorizontal: 12,
                paddingVertical: 10,
                color: c.ink,
                fontFamily: "Body",
                fontSize: 14,
              }}
            />
            <Pressable
              accessibilityRole="button"
              disabled={loading || !question.trim()}
              onPress={() => void ask()}
              style={{
                backgroundColor: c.accent,
                paddingHorizontal: 15,
                paddingVertical: 11,
                borderRadius: 10,
                opacity: loading || !question.trim() ? 0.55 : 1,
              }}
            >
              <Text style={{ color: "#fffaf1", fontWeight: "600" }}>Ask</Text>
            </Pressable>
          </View>
        </View>
      </View>
    </Modal>
  );
}
