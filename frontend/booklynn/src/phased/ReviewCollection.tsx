import React, { useCallback, useEffect, useMemo, useState } from "react";
import {
  ActivityIndicator,
  Pressable,
  ScrollView,
  Text,
  TextInput,
  View,
  useWindowDimensions,
} from "react-native";
import { api } from "../api";
import { palette } from "../model";
import { clean, type Book } from "../library/model";
import { ReviewPageRenderer } from "./ReviewPageRenderer";
import { exportReviewPdf, exportReviewPng, shareReviewTextOrNative } from "./reviewExport";
import type {
  IllustratedReviewDesign,
  IllustratedReviewDocument,
  IllustratedReviewRecord,
} from "./types";

type Props = {
  token: string;
  dark: boolean;
  books: Book[];
  onOpenStudio: (book: Book, existing?: IllustratedReviewRecord) => void;
  onBack: () => void;
};

export function ReviewCollection({
  token,
  dark,
  books,
  onOpenStudio,
  onBack,
}: Props) {
  const c = palette(dark);
  const { width } = useWindowDimensions();
  const wide = width >= 860;

  const [reviews, setReviews] = useState<IllustratedReviewRecord[]>([]);
  const [missingBooks, setMissingBooks] = useState<{ id: string; title: string; completed_at?: string }[]>([]);
  const [search, setSearch] = useState("");
  const [genreFilter, setGenreFilter] = useState("All");
  const [yearFilter, setYearFilter] = useState("All");
  const [sortBy, setSortBy] = useState<"date" | "rating">("date");
  const [loading, setLoading] = useState(true);
  const [notice, setNotice] = useState("");

  const load = useCallback(async () => {
    setLoading(true);
    try {
      const res = await api<{
        reviews: IllustratedReviewRecord[];
        completedWithoutReview: { id: string; title: string; completed_at?: string }[];
      }>("/illustrated-reviews", token);
      setReviews(res.reviews || []);
      setMissingBooks(res.completedWithoutReview || []);
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not load illustrated review gallery.");
    } finally {
      setLoading(false);
    }
  }, [token]);

  useEffect(() => {
    void load();
  }, [load]);

  const bookMap = useMemo(() => new Map(books.map((b) => [b.id, b])), [books]);

  const genres = useMemo(() => {
    const set = new Set<string>();
    books.forEach((b) => {
      if (b.details.genre) set.add(b.details.genre);
    });
    return ["All", ...set];
  }, [books]);

  const years = useMemo(() => {
    const set = new Set<string>();
    reviews.forEach((r) => {
      const y = (bookMap.get(r.book_id)?.completedAt || r.created_at || "").slice(0, 4);
      if (y) set.add(y);
    });
    return ["All", ...[...set].sort().reverse()];
  }, [reviews, bookMap]);

  const filtered = useMemo(() => {
    const q = clean(search);
    return reviews
      .filter((r) => {
        const b = bookMap.get(r.book_id);
        if (!b) return false;
        if (genreFilter !== "All" && b.details.genre !== genreFilter) return false;
        const y = (b.completedAt || r.created_at || "").slice(0, 4);
        if (yearFilter !== "All" && y !== yearFilter) return false;
        if (!q) return true;
        return clean(b.title).includes(q) || clean(b.author).includes(q) || clean(b.series).includes(q);
      })
      .sort((a, b) => {
        if (sortBy === "rating") return (b.rating_stars || 0) - (a.rating_stars || 0);
        return (b.updated_at || "").localeCompare(a.updated_at || "");
      });
  }, [reviews, bookMap, genreFilter, yearFilter, search, sortBy]);

  async function deleteReview(r: IllustratedReviewRecord) {
    try {
      await api(`/books/${r.book_id}/illustrated-reviews/${r.id}`, token, undefined, undefined, false, "DELETE");
      await load();
      setNotice("Deleted review page. The book, reading history, and Journal entries remain preserved.");
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not delete review.");
    }
  }

  return (
    <View style={{ gap: 14 }}>
      <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 8 }}>
        <View>
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            COMPLETED BOOK REVIEW COLLECTION
          </Text>
          <Text style={{ fontFamily: "Title", fontSize: 28, color: c.ink }}>
            Illustrated Review Gallery
          </Text>
        </View>
        <Pressable onPress={onBack} style={{ paddingHorizontal: 12, paddingVertical: 8, backgroundColor: c.well, borderRadius: 8 }}>
          <Text style={{ color: c.ink, fontSize: 13 }}>‹ Back to Journal</Text>
        </Pressable>
      </View>

      {!!notice && (
        <Pressable onPress={() => setNotice("")} style={{ padding: 10, backgroundColor: c.well, borderRadius: 8 }}>
          <Text style={{ color: c.ink, fontSize: 13 }}>{notice}</Text>
        </Pressable>
      )}

      {/* Completed books waiting for their review page */}
      {missingBooks.length > 0 && (
        <View style={{ backgroundColor: c.well, borderRadius: 11, borderWidth: 1, borderColor: c.brass, padding: 14, gap: 8 }}>
          <Text style={{ fontFamily: "Title", fontSize: 18, color: c.ink }}>
            Completed Books Ready for a Review Page ({missingBooks.length})
          </Text>
          <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 8 }}>
            {missingBooks.map((mb) => {
              const b = bookMap.get(mb.id);
              if (!b) return null;
              return (
                <Pressable
                  key={mb.id}
                  onPress={() => onOpenStudio(b)}
                  style={{ backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, paddingHorizontal: 12, paddingVertical: 9, borderRadius: 8 }}
                >
                  <Text style={{ fontFamily: "Title", fontSize: 15, color: c.ink }}>{b.title}</Text>
                  <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.accent }}>+ Create Review Page</Text>
                </Pressable>
              );
            })}
          </ScrollView>
        </View>
      )}

      <TextInput
        value={search}
        onChangeText={setSearch}
        placeholder="Search reviews by book, author, or series…"
        placeholderTextColor={c.meta}
        style={{ backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, borderRadius: 9, padding: 10, color: c.ink }}
      />

      <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 6 }}>
        {genres.map((g) => (
          <Pressable
            key={g}
            onPress={() => setGenreFilter(g)}
            style={{ paddingHorizontal: 10, paddingVertical: 6, borderRadius: 14, backgroundColor: genreFilter === g ? c.accent : c.well }}
          >
            <Text style={{ color: genreFilter === g ? "#fff" : c.ink, fontSize: 12 }}>{g}</Text>
          </Pressable>
        ))}
        {years.map((y) => (
          <Pressable
            key={y}
            onPress={() => setYearFilter(y)}
            style={{ paddingHorizontal: 10, paddingVertical: 6, borderRadius: 14, backgroundColor: yearFilter === y ? c.wood : c.well }}
          >
            <Text style={{ color: yearFilter === y ? "#fff" : c.ink, fontSize: 12 }}>{y === "All" ? "All Years" : y}</Text>
          </Pressable>
        ))}
        <Pressable
          onPress={() => setSortBy(sortBy === "date" ? "rating" : "date")}
          style={{ paddingHorizontal: 10, paddingVertical: 6, borderRadius: 14, backgroundColor: c.brass }}
        >
          <Text style={{ color: "#241812", fontSize: 12, fontWeight: "600" }}>
            Sort: {sortBy === "date" ? "Completion Date" : "Rating"}
          </Text>
        </Pressable>
      </ScrollView>

      {loading && <ActivityIndicator color={c.brass} />}

      {!loading && !filtered.length && (
        <View style={{ backgroundColor: c.paper, borderRadius: 12, borderWidth: 1, borderColor: c.line, padding: 18 }}>
          <Text style={{ color: c.meta, fontSize: 14 }}>
            No illustrated review pages yet. Complete a book or open any book’s Journal to craft your first scrapbook review page.
          </Text>
        </View>
      )}

      <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 16 }}>
        {filtered.map((rev) => {
          const b = bookMap.get(rev.book_id);
          if (!b) return null;
          let doc: IllustratedReviewDocument | null = null;
          let design: IllustratedReviewDesign | null = null;
          try {
            doc = JSON.parse(rev.document_json) as IllustratedReviewDocument;
            design = JSON.parse(rev.design_json) as IllustratedReviewDesign;
          } catch {}
          if (!doc || !design) return null;

          const thumbW = wide ? 265 : Math.min(310, width - 56);

          return (
            <View
              key={rev.id}
              style={{
                backgroundColor: c.paper,
                borderRadius: 12,
                borderWidth: 1,
                borderColor: c.line,
                padding: 12,
                gap: 10,
                width: thumbW + 24,
              }}
            >
              <Pressable onPress={() => onOpenStudio(b, rev)}>
                <ReviewPageRenderer
                  book={b}
                  token={token}
                  doc={doc}
                  design={design}
                  width={thumbW}
                />
              </Pressable>
              <View style={{ flexDirection: "row", gap: 6, flexWrap: "wrap" }}>
                <Pressable onPress={() => onOpenStudio(b, rev)} style={{ backgroundColor: c.accent, paddingHorizontal: 10, paddingVertical: 7, borderRadius: 7 }}>
                  <Text style={{ color: "#fffaf1", fontSize: 12 }}>Open / Edit</Text>
                </Pressable>
                <Pressable
                  onPress={() =>
                    void exportReviewPdf({ book: b, token, doc: doc!, design: design! })
                  }
                  style={{ backgroundColor: c.well, paddingHorizontal: 10, paddingVertical: 7, borderRadius: 7 }}
                >
                  <Text style={{ color: c.ink, fontSize: 12 }}>PDF</Text>
                </Pressable>
                <Pressable
                  onPress={() =>
                    void exportReviewPng({ book: b, token, doc: doc!, design: design! }).catch(() => {})
                  }
                  style={{ backgroundColor: c.well, paddingHorizontal: 10, paddingVertical: 7, borderRadius: 7 }}
                >
                  <Text style={{ color: c.ink, fontSize: 12 }}>PNG</Text>
                </Pressable>
                <Pressable
                  onPress={() => void shareReviewTextOrNative(b, doc!)}
                  style={{ backgroundColor: c.well, paddingHorizontal: 10, paddingVertical: 7, borderRadius: 7 }}
                >
                  <Text style={{ color: c.ink, fontSize: 12 }}>Share</Text>
                </Pressable>
                <Pressable
                  onPress={() => void deleteReview(rev)}
                  style={{ backgroundColor: "#7A2E2422", paddingHorizontal: 10, paddingVertical: 7, borderRadius: 7 }}
                >
                  <Text style={{ color: c.accent, fontSize: 12 }}>Delete</Text>
                </Pressable>
              </View>
            </View>
          );
        })}
      </View>
    </View>
  );
}
