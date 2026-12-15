import React, { useState, useEffect } from "react";
import {
  Image,
  View,
  Text,
  Pressable,
  TextInput,
  Platform,
} from "react-native";
import * as Picker from "expo-document-picker";
import { api } from "../api";
import { Room } from "../Room";
import { palette, type Answers } from "../model";
import { binding } from "./Volume";
import type { Book } from "./model";
import {
  type Figure,
  type ShelfScene,
  emptyScene,
  options,
  bounds,
  colors,
  ordered,
} from "./rig";

type Versions = {
  available: boolean;
  versions: { revision: number; scene: ShelfScene }[];
};
type Step = { scene: ShelfScene; label: string };
type Props = {
  token: string;
  a: Answers;
  dark: boolean;
  reduce: boolean;
  books: Book[];
  shelf: string;
  approved: (s: ShelfScene) => void;
  open: (book: Book) => void;
};
const swatches = [
  "#35271f",
  "#924239",
  "#da9647",
  "#456655",
  "#425e85",
  "#874c75",
  "#edcdab",
  "#faf0db",
];
export async function homeScene(token: string) {
  const result = await api<Versions>("/studio/home", token);
  return result.versions[0]?.scene;
}
export function Studio({
  token,
  a,
  dark,
  reduce,
  books,
  shelf,
  approved,
  open,
}: Props) {
  const path = "/studio/" + shelf,
    c = palette(dark);
  const [versions, setVersions] = useState<Versions>(),
    [steps, setSteps] = useState<Step[]>([
      { scene: emptyScene, label: "Original" },
    ]),
    [at, setAt] = useState(0);
  const [busy, wait] = useState(false),
    [message, say] = useState(""),
    [zoom, focus] = useState(false),
    [expanded, expand] = useState(false),
    [prompt, type] = useState(""),
    [photo, attach] = useState<string>(),
    [confirm, ask] = useState(false),
    [reload, refresh] = useState(0);
  const [last, remember] = useState<{
    base: Step[];
    instruction: string;
    photo?: string;
  }>();
  const [snapshot, preview] = useState(""),
    [widget, compose] = useState(false);
  const saved = versions?.versions[0];
  const scene = steps[at].scene,
    f = scene.figure;
  const list = ordered(books, scene.order);
  const [selected, select] = useState("");
  const current = list.findIndex((b) => b.id === selected);
  useEffect(() => {
    let live = true;
    api<Versions>(path, token)
      .then((result) => {
        if (!live) return;
        setVersions(result);
        setSteps([
          {
            scene: result.versions[0]?.scene ?? {
              ...emptyScene,
              wood: a.wood === "Mahogany" ? "Mahogany" : "Antique oak",
            },
            label: "Original",
          },
        ]);
        setAt(0);
        remember(undefined);
        say("");
        ask(false);
      })
      .catch((e) => {
        if (live) say(e.message);
      });
    return () => {
      live = false;
    };
  }, [path, token, reload, a.wood]);
  const label = (s: string) => (
    <Text style={{ color: c.body, lineHeight: 21 }}>{s}</Text>
  );
  const row = {
    flexDirection: "row" as const,
    flexWrap: "wrap" as const,
    gap: 7,
    alignItems: "center" as const,
  };
  const button = (s: string, action: () => void, on = false, key = s) => (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ selected: on, disabled: busy }}
      disabled={busy}
      key={key}
      onPress={action}
      style={{
        minHeight: 44,
        justifyContent: "center",
        borderRadius: 9,
        paddingHorizontal: 12,
        borderWidth: 1,
        borderColor: on ? c.brass : c.line,
        backgroundColor: on ? c.ink : c.well,
      }}
    >
      <Text style={{ color: on ? c.bg : c.ink, fontWeight: "600" }}>{s}</Text>
    </Pressable>
  );
  function change(
    update: Partial<ShelfScene>,
    description: string,
    base = steps.slice(0, at + 1),
  ) {
    const next = [
      ...base,
      {
        scene: { ...base[base.length - 1].scene, ...update },
        label: description,
      },
    ].slice(-80);
    setSteps(next);
    setAt(next.length - 1);
    ask(false);
    say("");
    remember(undefined);
  }
  function adjust(k: keyof Figure, v: string | number) {
    change({ figure: { ...f, [k]: v }, visible: true }, k + " → " + v);
  }
  function arrange(items: Book[], name: string) {
    change({ order: items.map((b) => b.id) }, name);
  }
  function move(by: number) {
    const next = list.slice();
    next.splice(current + by, 0, ...next.splice(current, 1));
    arrange(next, "Move " + list[current].title);
  }
  async function run(task: () => Promise<void>) {
    if (busy) return;
    wait(true);
    say("");
    try {
      await task();
    } catch (e) {
      say(e instanceof Error ? e.message : "Request failed.");
    } finally {
      wait(false);
    }
  }
  async function reference() {
    const result = await Picker.getDocumentAsync({
      type: ["image/png", "image/jpeg"],
      copyToCacheDirectory: false,
    });
    if (result.canceled) return;
    const asset = result.assets[0];
    if (!asset.size || asset.size > 2000000)
      throw Error("Choose a JPEG or PNG under 2 MB.");
    if (Platform.OS === "web") {
      const file = asset.file;
      if (!file) throw Error("Cannot read this image.");
      const value = await new Promise<string>((resolve, reject) => {
        const reader = new FileReader();
        reader.onload = () => resolve(String(reader.result));
        reader.onerror = () => reject(Error("Cannot read this image."));
        reader.readAsDataURL(file);
      });
      attach(value);
    } else {
      const fs = await import("expo-file-system/legacy");
      const encoded = await fs.readAsStringAsync(asset.uri, {
        encoding: fs.EncodingType.Base64,
      });
      attach("data:" + asset.mimeType + ";base64," + encoded);
    }
  }
  function generate(
    req = {
      base: steps.slice(0, at + 1),
      instruction: prompt.trim(),
      photo,
    } as { base: Step[]; instruction: string; photo?: string },
  ) {
    void run(async () => {
      if (!req.instruction) throw Error("Describe a change first.");
      const original = req.base[req.base.length - 1].scene.figure;
      const answer = await api<{
        limitation?: string;
        patch?: Partial<Figure>;
      }>(path + "/edit", token, {
        instruction: req.instruction,
        context: req.base.slice(-8).map((s) => s.label),
        figure: original,
        photo: req.photo,
      });
      if (!answer.patch)
        throw Error(answer.limitation || "No supported changes returned.");
      const diff = Object.entries(answer.patch).filter(
        ([k, v]) => original[k as keyof Figure] !== v,
      );
      if (!diff.length) throw Error("No new changes returned.");
      change(
        { visible: true, figure: { ...original, ...answer.patch } },
        req.instruction +
          " · " +
          diff.map(([k, v]) => k + " → " + v).join(", "),
        req.base,
      );
      remember(req);
      type("");
      attach(undefined);
      focus(true);
    });
  }
  const input = (
    name: string,
    value: string,
    fn: (v: string) => void,
    max = 800,
  ) => (
    <TextInput
      accessibilityLabel={name}
      placeholder={name}
      placeholderTextColor={c.meta}
      editable={!busy}
      style={{
        color: c.ink,
        borderColor: c.line,
        borderWidth: 1,
        borderRadius: 8,
        padding: 12,
        minHeight: 46,
      }}
      value={value}
      onChangeText={fn}
      maxLength={max}
      multiline={max > 60}
    />
  );
  if (!versions)
    return (
      <View>
        {label(message || "Loading shelf…")}
        {message && button("Retry shelf", () => refresh(reload + 1))}
      </View>
    );
  return (
    <View style={{ gap: 12 }}>
      {widget && saved ? (
        <View style={{ gap: 10 }}>
          {label("Approved widget · version " + saved.revision)}
          {snapshot ? (
            <Image
              accessibilityLabel="Rendered shelf snapshot"
              source={{ uri: snapshot }}
              resizeMode="contain"
              style={{ width: "100%", height: 255 }}
            />
          ) : (
            <Room
              key={"snapshot" + saved.revision}
              capture={preview}
              a={{ ...a, wood: saved.scene.wood }}
              dark={dark}
              reduce={true}
              figure={saved.scene.visible ? saved.scene.figure : undefined}
              volumes={ordered(books, saved.scene.order)
                .slice(0, 19)
                .map((b) => ({ id: b.id, color: binding(b.id) }))}
            />
          )}
          {button("Return to studio", () => compose(false))}
        </View>
      ) : (
        <>
          <Room
            key="editor"
            a={{ ...a, wood: scene.wood }}
            dark={dark}
            reduce={reduce}
            figure={scene.visible ? f : undefined}
            focus={zoom && scene.visible}
            volumes={list
              .slice(0, 19)
              .map((b) => ({ id: b.id, color: binding(b.id) }))}
            openBook={(id) => {
              const b = list.find((v) => v.id === id);
              if (b) open(b);
            }}
          />
          <View style={row}>
            {button(
              expanded ? "Collapse studio" : "Customize shelf",
              () => expand(!expanded),
              expanded,
            )}
            {scene.visible &&
              button(zoom ? "Show shelf" : "Inspect figurine", () =>
                focus(!zoom),
              )}
          </View>
          {saved &&
            button("Preview approved widget", () => {
              preview("");
              compose(true);
            })}
          {expanded && (
            <>
              <Text style={{ fontSize: 22, color: c.ink, fontWeight: "600" }}>
                Figurine studio
              </Text>
              {label("Original Booklynn model · " + scene.name)}
              <View style={row}>
                {button(
                  scene.visible ? "Remove figurine" : "Place figurine",
                  () => {
                    change({ visible: !scene.visible }, "Toggle figurine");
                    focus(!scene.visible);
                  },
                )}
                {at > 0 &&
                  button("Undo edit", () => {
                    setAt(at - 1);
                    ask(false);
                    remember(undefined);
                    say("");
                  })}
                {at < steps.length - 1 &&
                  button("Redo edit", () => {
                    setAt(at + 1);
                    ask(false);
                    say("");
                  })}
              </View>
              {steps.slice(Math.max(1, at - 3), at + 1).map((s, i) => (
                <Text key={i} style={{ color: c.body }}>
                  {s.label}
                </Text>
              ))}
              {label(
                versions.available
                  ? "AI edits use your current model and up to eight recent edits. Send only photos you have permission to share with the provider."
                  : "AI provider unavailable. Manual editing is available.",
              )}
              {input("Describe a change", prompt, type)}
              <View style={row}>
                {versions.available &&
                  button(photo ? "Remove reference" : "Reference photo", () =>
                    photo ? attach(undefined) : void run(reference),
                  )}
                {button(
                  photo ? "Send photo and instruction" : "Preview AI edit",
                  () => generate(),
                )}
                {last &&
                  button("Regenerate" + (last.photo ? " with photo" : ""), () =>
                    generate(last),
                  )}
              </View>
              {!!message && (
                <Text accessibilityLiveRegion="polite" style={{ color: c.ink }}>
                  {message}
                </Text>
              )}
              {busy && label("Working…")}
              {confirm ? (
                <>
                  {label(
                    "Publish this version to your synchronized shelf? Only the configuration is saved.",
                  )}
                  <View style={row}>
                    {button(
                      "Confirm and save",
                      () =>
                        void run(async () => {
                          const saved = await api<Versions>(path, token, {
                            scene,
                            revision: versions.versions[0]?.revision ?? 0,
                          });
                          setVersions(saved);
                          approved(scene);
                          ask(false);
                          say(
                            "Approved version " +
                              saved.versions[0].revision +
                              " saved.",
                          );
                          remember(undefined);
                          attach(undefined);
                        }),
                      true,
                    )}
                    {button("Cancel save", () => ask(false))}
                  </View>
                </>
              ) : (
                button("Review and save", () => ask(true), true)
              )}
              <View style={row}>
                {button("Reload saved shelf", () => refresh(reload + 1))}
                {versions.versions.map((v) =>
                  button("Version " + v.revision, () =>
                    change(v.scene, "Preview version " + v.revision),
                  ),
                )}
              </View>
              {scene.visible && (
                <>
                  {input(
                    "Figurine name",
                    scene.name,
                    (name) => change({ name }, "Rename"),
                    60,
                  )}
                  {Object.entries(options).map(([key, items]) => (
                    <View key={key} style={row}>
                      {label(key)}
                      {items.map((v) =>
                        button(
                          v,
                          () => adjust(key as keyof Figure, v),
                          f[key as keyof Figure] === v,
                        ),
                      )}
                    </View>
                  ))}
                  {Object.keys(colors).map((key) => (
                    <View key={key} style={row}>
                      {label(key)}
                      {swatches.map((v) => (
                        <Pressable
                          disabled={busy}
                          accessibilityRole="button"
                          accessibilityLabel={key + " " + v}
                          key={v}
                          onPress={() => adjust(key as keyof Figure, v)}
                          style={{
                            width: 44,
                            height: 44,
                            borderRadius: 22,
                            backgroundColor: v,
                            borderColor: c.ink,
                            borderWidth: f[key as keyof Figure] === v ? 4 : 1,
                          }}
                        />
                      ))}
                    </View>
                  ))}
                  {Object.entries(bounds).map(([key, [min, max]]) => {
                    const k = key as keyof typeof bounds,
                      v = f[k],
                      step = k === "x" ? 20 : 10;
                    return (
                      <View key={key} style={row}>
                        {button("− " + k, () =>
                          adjust(k, Math.max(min, v - step)),
                        )}
                        {label(String(v))}
                        {button("+ " + k, () =>
                          adjust(k, Math.min(max, v + step)),
                        )}
                      </View>
                    );
                  })}
                </>
              )}
              {label("Shelf finish")}
              <View style={row}>
                {["Antique oak", "Mahogany", "Walnut"].map((v) =>
                  button(v, () => change({ wood: v }, v), scene.wood === v),
                )}
              </View>
              {label("Arrangement · first 19 books shown in 3D")}
              <View style={row}>
                {button("Alphabetical", () =>
                  arrange(
                    [...list].sort((a, b) => a.title.localeCompare(b.title)),
                    "Title order",
                  ),
                )}
                {button("Rainbow", () => {
                  const spectrum = [
                    "#67312b",
                    "#854b37",
                    "#785330",
                    "#375348",
                    "#2c4652",
                    "#444461",
                  ];
                  arrange(
                    [...list].sort(
                      (a, b) =>
                        spectrum.indexOf(binding(a.id)) -
                        spectrum.indexOf(binding(b.id)),
                    ),
                    "Rainbow bindings",
                  );
                })}
                {button("Shuffle", () => {
                  const items = [...list];
                  for (let i = items.length - 1; i > 0; i--) {
                    const j = Math.floor(Math.random() * (i + 1));
                    [items[i], items[j]] = [items[j], items[i]];
                  }
                  arrange(items, "Shuffle");
                })}
                {button("Restore original", () =>
                  change({ order: steps[0].scene.order }, "Restore order"),
                )}
              </View>
              <View style={row}>
                {list
                  .slice(0, 19)
                  .map((b) =>
                    button(
                      b.title,
                      () => select(b.id),
                      b.id === selected,
                      b.id,
                    ),
                  )}
              </View>
              <View style={row}>
                {current > 0 && button("Move earlier", () => move(-1))}
                {current >= 0 &&
                  current < list.length - 1 &&
                  button("Move later", () => move(1))}
              </View>
            </>
          )}
        </>
      )}
    </View>
  );
}
