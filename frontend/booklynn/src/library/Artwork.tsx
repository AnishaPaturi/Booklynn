import React, { useState } from "react";
import { View, Text, Pressable } from "react-native";
import { Image } from "expo-image";
import Slider from "@react-native-community/slider";
import * as Picker from "expo-document-picker";
import { api } from "../api";
import { palette } from "../model";
import type { Book, Draft } from "./model";
import { validIsbn } from "./model";

export function multipart(asset: Picker.DocumentPickerAsset) {
  const form = new FormData();
  if (asset.file) form.append("file", asset.file, asset.name);
  else
    form.append("file", {
      uri: asset.uri,
      name: asset.name,
      type: asset.mimeType || "application/octet-stream",
    } as unknown as Blob);
  return form;
}
export async function metadata(
  asset: Picker.DocumentPickerAsset,
  token: string,
): Promise<Draft> {
  if ((asset.size || 0) > 512 * 1024 * 1024)
    throw Error("Metadata preview supports files up to 512 MB.");
  if (asset.name.toLowerCase().endsWith(".txt")) return {};
  type Metadata = {
    title?: string;
    author?: string;
    isbn?: string;
    series?: string;
    pages?: number;
    description?: string;
    genre?: string;
    language?: string;
    durationSeconds?: number;
  };
  const m = await api<Metadata>("/library/inspect", token, multipart(asset));
  const data: Draft = {
    author: m.author || "",
    series: m.series || "",
    description: m.description?.slice(0, 10000) || "",
    genre: m.genre || "",
    language: m.language || "",
  };
  if (m.title) data.title = m.title;
  if (m.isbn && validIsbn(m.isbn)) data.isbn = m.isbn;
  if (m.pages && m.pages > 0) data.totalPages = String(m.pages);
  if (m.durationSeconds && m.durationSeconds > 0)
    data.audioDurationSeconds = String(m.durationSeconds);
  return data;
}
type Side = "spine" | "back";
type Props = {
  book: Book;
  token: string;
  dark: boolean;
  run: (fn: () => Promise<void>) => Promise<void>;
  reload: () => Promise<void>;
  busy: boolean;
  remove: (path: string, name: string) => void;
};
const bounds = { left: 0, top: 0, right: 100, bottom: 100 };
export function Artwork({
  book,
  token,
  dark,
  run,
  reload,
  busy,
  remove,
}: Props) {
  const [source, choose] = useState<Picker.DocumentPickerAsset>();
  const [side, select] = useState<Side>("spine");
  const [box, crop] = useState(bounds);
  const [ratio, resize] = useState(1);
  const c = palette(dark);
  const path = "/library/" + book.id + "/jacket/";
  function button(title: string, press: () => void) {
    return (
      <Pressable
        disabled={busy}
        accessibilityRole="button"
        onPress={press}
        style={{
          borderWidth: 1,
          borderColor: c.line,
          padding: 13,
          borderRadius: 8,
          backgroundColor: c.paper,
        }}
      >
        <Text style={{ textAlign: "center", color: c.body }}>{title}</Text>
      </Pressable>
    );
  }
  async function start(value: Side) {
    const result = await Picker.getDocumentAsync({
      type: ["image/jpeg", "image/png"],
      copyToCacheDirectory: true,
    });
    if (result.canceled) return;
    const file = result.assets[0];
    if ((file.size || 0) > 12 * 1024 * 1024)
      throw Error("Choose an image up to 12 MB.");
    select(value);
    crop(bounds);
    choose(file);
  }
  if (!source)
    return (
      <View style={{ gap: 9 }}>
        {(["spine", "back"] as const).map((s) => (
          <View key={s} style={{ gap: 6 }}>
            {button(
              (book[s] ? "Replace " : "Upload ") + s + " artwork",
              () => void run(() => start(s)),
            )}
            {!!book[s] &&
              button("Remove " + s + " artwork", () =>
                remove(path + s, s + " artwork"),
              )}
          </View>
        ))}
      </View>
    );
  return (
    <View style={{ gap: 10 }}>
      <Text style={{ color: c.body }}>
        Isolate the {side} of this edition. Use a straight, well-lit JPEG or
        PNG. Crop away the cover, hands and background.
      </Text>
      <View
        style={{
          width: "100%",
          maxWidth: Math.min(520, 320 * ratio),
          alignSelf: "center",
          aspectRatio: ratio,
        }}
      >
        <Image
          source={{ uri: source.uri }}
          style={{ width: "100%", height: "100%" }}
          contentFit="fill"
          onLoad={(e) => resize(e.source.width / e.source.height)}
        />
        <View
          style={{
            position: "absolute",
            left: `${box.left}%`,
            top: `${box.top}%`,
            width: `${box.right - box.left}%`,
            height: `${box.bottom - box.top}%`,
            borderWidth: 2,
            borderColor: "#ffe49c",
            backgroundColor: "#f3d69222",
          }}
        />
      </View>
      {(Object.keys(bounds) as (keyof typeof bounds)[]).map((key) => (
        <View key={key}>
          <Text style={{ color: c.body }}>
            {key} · {box[key]}%
          </Text>
          <Slider
            accessibilityLabel={key + " crop"}
            thumbTintColor={c.brass}
            minimumTrackTintColor={c.accent}
            value={box[key]}
            minimumValue={
              key === "right"
                ? box.left + 1
                : key === "bottom"
                  ? box.top + 1
                  : 0
            }
            maximumValue={
              key === "left"
                ? box.right - 1
                : key === "top"
                  ? box.bottom - 1
                  : 100
            }
            step={1}
            onValueChange={(v) => crop((old) => ({ ...old, [key]: v }))}
          />
        </View>
      ))}
      {button(
        "Save " + side + " crop",
        () =>
          void run(async () => {
            const params = Object.entries(box)
              .map(([k, v]) => k + "=" + v)
              .join("&");
            await api(path + side + "?" + params, token, multipart(source));
            choose(undefined);
            await reload();
          }),
      )}
      {button("Cancel crop", () => choose(undefined))}
    </View>
  );
}
