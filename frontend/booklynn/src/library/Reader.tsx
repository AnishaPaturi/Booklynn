import { useState, useEffect, useRef } from "react";
import {
  Text,
  View,
  Pressable,
  Platform,
  ActivityIndicator,
} from "react-native";
import { api } from "../api";
import { palette } from "../model";
import { duration } from "./model";
export type Attachment = {
  id: string;
  fileFormat: string;
  fileName: string;
  fileSizeBytes: number;
};
export const audioFile = (file: Attachment) =>
  ["M4A", "M4B", "MP3"].includes(file.fileFormat.toUpperCase());
type Section = {
  chapter: number;
  chunks: { index: number; text: string }[];
  hasNextChapter: boolean;
};
type Position = {
  bookFileId: string;
  positionData?: string;
  audioPositionMs?: number;
};
type Params = {
  file: Attachment;
  bookId: string;
  dark: boolean;
  token: string;
  top: () => void;
};

export default function Reader({ file, bookId, dark, token, top }: Params) {
  const c = palette(dark),
    audio = audioFile(file),
    path = "/books/" + bookId + "/files/" + file.id;
  const [section, show] = useState<Section>(),
    [offset, jump] = useState(0),
    [notice, say] = useState(""),
    [pending, wait] = useState(false),
    [url, setUrl] = useState("");
  const begin = useRef(0),
    element = useRef<HTMLAudioElement>(null);
  useEffect(() => {
    const ctrl = new AbortController();
    let src = "";
    async function load() {
      const list = await api<Position[]>(
        "/reading-progress",
        token,
        undefined,
        ctrl.signal,
      );
      const position = list.find((p) => p.bookFileId === file.id);
      if (audio) {
        if (Platform.OS !== "web" || file.fileSizeBytes > 100 * 1024 * 1024)
          throw Error(
            "Inline playback is available on web for tracks up to 100 MB. Your imported track is saved.",
          );
        begin.current = (position?.audioPositionMs || 0) / 1000;
        const blob = await api<Blob>(path, token, undefined, ctrl.signal, true);
        if (!ctrl.signal.aborted) {
          src = URL.createObjectURL(blob);
          setUrl(src);
        }
      } else {
        let chapter = 1,
          index = 0;
        try {
          const saved = JSON.parse(position?.positionData || "{}");
          if (saved.booklynnText === 1) {
            chapter = saved.chapter;
            index = saved.index;
          }
        } catch {}
        const data = await api<Section>(
          path + "/text?chapter=" + chapter,
          token,
          undefined,
          ctrl.signal,
        );
        if (!ctrl.signal.aborted) {
          show(data);
          jump(Math.max(0, Math.min(index, data.chunks.length - 1)));
        }
      }
    }
    load().catch((e) => {
      if (!ctrl.signal.aborted) say(e.message);
    });
    return () => {
      ctrl.abort();
      if (src) URL.revokeObjectURL(src);
    };
  }, [audio, path, token, file.id, file.fileSizeBytes]);
  async function move(delta: number) {
    if (pending) return;
    wait(true);
    say("");
    try {
      if (audio) {
        const player = element.current;
        if (!player || !Number.isFinite(player.duration))
          throw Error("Wait for the track to finish loading.");
        await api(
          "/reading-progress/" + file.id,
          token,
          {
            format: file.fileFormat,
            audioPositionMs: Math.round(1000 * player.currentTime),
            audioDurationMs: Math.round(1000 * player.duration),
            progressPercentage: Number(
              ((player.currentTime * 100) / player.duration).toFixed(2),
            ),
          },
          undefined,
          false,
          "PUT",
        );
        say("Position saved at " + duration(player.currentTime));
        return;
      }
      if (!section) return;
      let next = section,
        index = offset + delta;
      if (index < 0 || index >= section.chunks.length) {
        next = await api<Section>(
          path + "/text?chapter=" + (section.chapter + (index < 0 ? -1 : 1)),
          token,
        );
        index = index < 0 ? next.chunks.length - 1 : 0;
      }
      await api(
        "/reading-progress/" + file.id,
        token,
        {
          format: file.fileFormat,
          positionData: JSON.stringify({
            booklynnText: 1,
            chapter: next.chapter,
            index,
          }),
        },
        undefined,
        false,
        "PUT",
      );
      show(next);
      jump(index);
      say("Position saved");
      top();
    } catch (e) {
      say(e instanceof Error ? e.message : "Could not save.");
    } finally {
      wait(false);
    }
  }
  function button(name: string, n: number) {
    return (
      <Pressable
        disabled={pending}
        accessibilityRole="button"
        onPress={() => void move(n)}
      >
        <Text style={{ padding: 12, color: c.body, backgroundColor: c.paper }}>
          {name}
        </Text>
      </Pressable>
    );
  }
  return (
    <View style={{ gap: 14 }}>
      <Text style={{ fontFamily: "Title", fontSize: 22, color: c.ink }}>
        {file.fileName}
      </Text>
      {!!notice && <Text style={{ color: c.body }}>{notice}</Text>}
      {!notice && !url && !section && <ActivityIndicator color={c.accent} />}
      {Platform.OS === "web" && !!url && (
        <>
          <audio
            ref={element}
            src={url}
            controls
            style={{ width: "100%" }}
            onLoadedMetadata={(e) => {
              e.currentTarget.currentTime = begin.current;
            }}
            onError={() => say("This browser could not play the file.")}
          />
          {button("Save listening position", 0)}
        </>
      )}
      {section && (
        <>
          <Text style={{ color: c.meta, fontFamily: "Mono" }}>
            EXTRACTED TEXT · {section.chapter}.{offset + 1}
          </Text>
          <Text
            selectable
            style={{
              fontFamily: "Title",
              color: c.body,
              fontSize: 21,
              lineHeight: 33,
            }}
          >
            {section.chunks[offset]?.text ||
              "This file has no extractable text."}
          </Text>
          <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 8 }}>
            {(offset > 0 || section.chapter > 1) && button("Previous", -1)}
            {!!section.chunks.length && button("Save position", 0)}
            {(offset + 1 < section.chunks.length || section.hasNextChapter) &&
              button("Next", 1)}
          </View>
        </>
      )}
    </View>
  );
}
