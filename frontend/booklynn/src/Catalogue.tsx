import React, { useState, useEffect } from "react";
import { View, Pressable, Text, TextInput } from "react-native";
import { Image } from "expo-image";
import { api } from "./api";
import { palette } from "./model";
type Edition = {
  title: string;
  author: string;
  isbn: string;
  key: string;
  cover: number;
};
export function Catalogue({
  token,
  dark,
  choose,
}: {
  token: string;
  dark: boolean;
  choose: (book: Edition) => void;
}) {
  const c = palette(dark);
  const [q, query] = useState(""),
    [items, results] = useState<Edition[]>([]),
    [status, note] = useState("");
  useEffect(() => {
    const ctrl = new AbortController();
    results([]);
    note("");
    if (q.trim().length < 3) return;
    const timer = setTimeout(() => {
      note("Searching Open Library…");
      api<Edition[]>(
        "/catalogue?q=" + encodeURIComponent(q.trim()),
        token,
        undefined,
        ctrl.signal,
      )
        .then((data) => {
          if (!ctrl.signal.aborted) {
            results(data);
            note(
              data.length
                ? "Select an edition to review below."
                : "No editions found. Try another title or enter it manually.",
            );
          }
        })
        .catch(() => {
          if (!ctrl.signal.aborted)
            note("Catalogue unavailable. Try again or enter a book manually.");
        });
    }, 1050);
    return () => {
      ctrl.abort();
      clearTimeout(timer);
    };
  }, [q, token]);
  return (
    <View style={{ gap: 9 }}>
      <TextInput
        accessibilityLabel="Search Open Library"
        placeholder="Search Open Library"
        placeholderTextColor={c.meta}
        maxLength={100}
        value={q}
        onChangeText={query}
        style={{
          color: c.ink,
          fontSize: 16,
          padding: 14,
          backgroundColor: c.paper,
          borderWidth: 1,
          borderColor: c.line,
          borderRadius: 10,
        }}
      />
      {!!status && <Text style={{ color: c.body }}>{status}</Text>}
      {items.map((b) => (
        <Pressable
          key={b.key}
          accessibilityRole="button"
          onPress={() => {
            choose(b);
            query("");
          }}
          style={{
            flexDirection: "row",
            padding: 12,
            backgroundColor: c.paper,
            borderRadius: 8,
            gap: 12,
          }}
        >
          {b.cover > 0 && (
            <Image
              source={{
                uri:
                  "https://covers.openlibrary.org/b/id/" + b.cover + "-S.jpg",
              }}
              style={{ width: 42, height: 64 }}
              contentFit="contain"
            />
          )}
          <View style={{ flex: 1 }}>
            <Text style={{ color: c.ink, fontSize: 17 }}>{b.title}</Text>
            <Text style={{ color: c.body }}>
              {b.author} · {b.key} {b.isbn}
            </Text>
          </View>
        </Pressable>
      ))}
    </View>
  );
}
