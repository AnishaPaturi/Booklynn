import React, { useEffect, useState } from "react";
import { Modal, Pressable, Text, TextInput, View } from "react-native";
import Animated, { FadeIn, ZoomIn, useReducedMotion } from "react-native-reanimated";
import Svg, { Circle, Path, Polygon, Text as SvgText } from "react-native-svg";
import { palette } from "../model";
import type { Book } from "../library/model";

type Props = {
  visible: boolean;
  dark: boolean;
  book?: Book;
  initialPage?: number;
  initialTotalPages?: number;
  onConfirmComplete: (
    book: Book,
    completedAt: string,
    stars: number,
    reviewText: string,
  ) => Promise<void>;
  onCreateIllustratedReview: (book: Book) => void;
  onClose: () => void;
};

export function CompletionModal({
  visible,
  dark,
  book,
  initialPage,
  initialTotalPages,
  onConfirmComplete,
  onCreateIllustratedReview,
  onClose,
}: Props) {
  const c = palette(dark);
  const reduce = useReducedMotion();
  const [completedAt, setCompletedAt] = useState(
    new Date().toISOString().slice(0, 10),
  );
  const [stars, setStars] = useState(book?.stars ?? 0);
  const [reviewText, setReviewText] = useState(book?.review || "");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [sealed, setSealed] = useState(false);

  useEffect(() => {
    if (visible && book) {
      setCompletedAt(book.completedAt || new Date().toISOString().slice(0, 10));
      setStars(book.stars ?? 0);
      setReviewText(book.review || "");
      setError("");
      setSealed(false);
    }
  }, [visible, book]);

  if (!book) return null;

  async function submit() {
    if (!book || busy) return;
    setBusy(true);
    setError("");
    try {
      await onConfirmComplete(book, completedAt, stars, reviewText);
      setSealed(true);
    } catch (e) {
      setError(e instanceof Error ? e.message : "Could not complete book.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <Modal visible={visible} transparent animationType="fade" onRequestClose={onClose}>
      <View
        style={{
          flex: 1,
          backgroundColor: "#00000088",
          justifyContent: "center",
          padding: 18,
        }}
      >
        <View
          style={{
            backgroundColor: c.paper,
            borderRadius: 16,
            borderWidth: 1,
            borderColor: c.brass,
            maxWidth: 480,
            width: "100%",
            alignSelf: "center",
            padding: 20,
            gap: 12,
          }}
        >
          {sealed ? (
            <Animated.View
              entering={reduce ? undefined : ZoomIn.duration(850)}
              style={{ alignItems: "center", gap: 14, paddingVertical: 8 }}
            >
              <Svg width={126} height={126} viewBox="0 0 120 120">
                <Circle cx="60" cy="60" r="52" fill="#7A2E24" stroke="#4A1711" strokeWidth="3" />
                <Circle cx="60" cy="60" r="42" fill="none" stroke="#C29B47" strokeWidth="2" strokeDasharray="4 3" />
                <Polygon
                  points="60,24 67,44 88,44 71,57 77,77 60,65 43,77 49,57 32,44 53,44"
                  fill="#C29B47"
                />
                <Path d="M40 94 L48 114 L60 105 L72 114 L80 94" fill="#6B2D25" />
                <SvgText x="60" y="96" fontSize="9" fontWeight="bold" fill="#FBF8F3" textAnchor="middle">
                  COMPLETED
                </SvgText>
              </Svg>
              <Text style={{ fontFamily: "Title", fontSize: 25, color: c.ink, textAlign: "center" }}>
                Completed: {book.title}
              </Text>
              <Text style={{ fontFamily: "Body", fontSize: 14, color: c.body, textAlign: "center" }}>
                Your reading session, goals, and Journal entries are preserved. Ready to craft a personalized illustrated review page?
              </Text>
              <Pressable
                accessibilityRole="button"
                onPress={() => {
                  onClose();
                  onCreateIllustratedReview(book);
                }}
                style={{
                  backgroundColor: c.accent,
                  paddingHorizontal: 18,
                  paddingVertical: 12,
                  borderRadius: 10,
                  width: "100%",
                }}
              >
                <Text style={{ color: "#fffaf1", textAlign: "center", fontWeight: "600", fontSize: 15 }}>
                  ✦ Create Illustrated Book Review Page
                </Text>
              </Pressable>
              <Pressable
                onPress={onClose}
                style={{ paddingHorizontal: 14, paddingVertical: 9 }}
              >
                <Text style={{ color: c.meta, fontSize: 13 }}>Maybe Later</Text>
              </Pressable>
            </Animated.View>
          ) : (
            <Animated.View entering={reduce ? undefined : FadeIn.duration(220)} style={{ gap: 11 }}>
              <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.brass }}>
                CONFIRM BOOK COMPLETION
              </Text>
              <Text style={{ fontFamily: "Title", fontSize: 24, color: c.ink }}>
                {book.title}
              </Text>
              <Text style={{ fontFamily: "Body", fontSize: 13, color: c.meta }}>
                {initialPage && initialTotalPages
                  ? `Final page ${initialPage} of ${initialTotalPages}`
                  : "Confirm completion date, rating, and optional reflection."}
              </Text>

              <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
                COMPLETION DATE (YYYY-MM-DD)
              </Text>
              <TextInput
                value={completedAt}
                onChangeText={setCompletedAt}
                style={{
                  backgroundColor: c.well,
                  borderWidth: 1,
                  borderColor: c.line,
                  borderRadius: 8,
                  padding: 10,
                  color: c.ink,
                }}
              />

              <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
                PERSONAL RATING ({stars} ★)
              </Text>
              <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 5 }}>
                {[0, 1, 2, 2.5, 3, 3.5, 4, 4.5, 5].map((s) => (
                  <Pressable
                    key={s}
                    onPress={() => setStars(s)}
                    style={{
                      paddingHorizontal: 9,
                      paddingVertical: 6,
                      borderRadius: 7,
                      backgroundColor: stars === s ? c.brass : c.well,
                    }}
                  >
                    <Text style={{ color: stars === s ? "#241812" : c.ink, fontSize: 12 }}>
                      {s} ★
                    </Text>
                  </Pressable>
                ))}
              </View>

              <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
                BRIEF REFLECTION (OPTIONAL)
              </Text>
              <TextInput
                multiline
                value={reviewText}
                onChangeText={setReviewText}
                placeholder="How did this story leave you feeling?"
                placeholderTextColor={c.meta}
                style={{
                  minHeight: 76,
                  backgroundColor: c.well,
                  borderWidth: 1,
                  borderColor: c.line,
                  borderRadius: 8,
                  padding: 10,
                  color: c.ink,
                }}
              />

              {!!error && <Text style={{ color: c.accent, fontSize: 13 }}>{error}</Text>}

              <View style={{ flexDirection: "row", gap: 8, marginTop: 4 }}>
                <Pressable
                  disabled={busy}
                  onPress={() => void submit()}
                  style={{
                    flex: 1,
                    backgroundColor: c.accent,
                    paddingVertical: 12,
                    borderRadius: 9,
                    opacity: busy ? 0.6 : 1,
                  }}
                >
                  <Text style={{ color: "#fffaf1", textAlign: "center", fontWeight: "600" }}>
                    {busy ? "Completing…" : "Confirm Completion"}
                  </Text>
                </Pressable>
                <Pressable
                  disabled={busy}
                  onPress={onClose}
                  style={{
                    backgroundColor: c.well,
                    paddingHorizontal: 14,
                    paddingVertical: 12,
                    borderRadius: 9,
                  }}
                >
                  <Text style={{ color: c.ink }}>Cancel</Text>
                </Pressable>
              </View>
            </Animated.View>
          )}
        </View>
      </View>
    </Modal>
  );
}
