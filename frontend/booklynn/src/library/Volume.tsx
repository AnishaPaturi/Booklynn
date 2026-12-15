import React, { useRef, useState, useEffect } from "react";
import {
  AppState,
  PanResponder,
  Platform,
  Pressable,
  Text,
  View,
} from "react-native";
import { GLView, ExpoWebGLRenderingContext } from "expo-gl";
import { Image } from "expo-image";
import * as T from "three";
import { Book } from "./model";
import { palette } from "../model";
import { api } from "../api";

export const binding = (id: string) =>
  ["#67312b", "#375348", "#444461", "#785330", "#854b37", "#2c4652"][
    [...id].reduce((v, k) => v + k.charCodeAt(0), 0) % 6
  ];
const cache = new Map<string, string>();
function useCover(book: Book, token: string) {
  const key = book.id + book.coverUpdatedAt;
  const [image, put] = useState({ key: "", uri: "" });
  useEffect(() => {
    if (!book.hasCover) return;
    let live = true;
    const cancel = new AbortController();
    const existing = cache.get(key);
    if (existing) put({ key, uri: existing });
    else
      api<Blob>(
        "/books/" + book.id + "/cover",
        token,
        undefined,
        cancel.signal,
        true,
      )
        .then((blob) => {
          const reader = new FileReader();
          reader.onload = () => {
            if (live && typeof reader.result === "string") {
              if (cache.size >= 12) cache.delete(cache.keys().next().value!);
              cache.set(key, reader.result);
              put({ key, uri: reader.result });
            }
          };
          reader.readAsDataURL(blob);
        })
        .catch(() => {});
    return () => {
      live = false;
      cancel.abort();
    };
  }, [book.id, book.hasCover, key, token]);
  return image.key === key
    ? image.uri
    : /^\d+$/.test(book.details.cover || "")
      ? "https://covers.openlibrary.org/b/id/" + book.details.cover + "-M.jpg"
      : "";
}
export function Jacket({
  book,
  token,
  width = 78,
}: {
  book: Book;
  token: string;
  width?: number;
}) {
  const uri = useCover(book, token);
  return (
    <View
      style={{
        width,
        height: width * 1.48,
        backgroundColor: binding(book.id || book.title),
        borderRadius: 3,
        overflow: "hidden",
        justifyContent: "center",
        padding: 5,
        borderLeftColor: "#24181266",
        borderLeftWidth: 4,
      }}
    >
      <Text
        numberOfLines={4}
        style={{
          color: "#fff0cf",
          textAlign: "center",
          fontSize: Math.max(12, width * 0.163),
          fontFamily: "Title",
        }}
      >
        {book.title}
      </Text>
      <Text
        numberOfLines={2}
        style={{
          color: "#efd69e",
          fontSize: Math.max(9, width * 0.102),
          textAlign: "center",
          marginTop: 6,
        }}
      >
        {book.author}
      </Text>
      {!!uri && (
        <Image
          source={{ uri }}
          contentFit="cover"
          style={{ position: "absolute", inset: 0 }}
        />
      )}
    </View>
  );
}
function cloth(book: Book, side: number) {
  const color = binding(book.id || book.title);
  if (Platform.OS === "web") {
    const el = document.createElement("canvas");
    el.width = 384;
    el.height = 576;
    const ctx = el.getContext("2d")!;
    ctx.fillStyle = color;
    ctx.fillRect(0, 0, 384, 576);
    ctx.fillStyle = "rgba(255,245,210,.04)";
    for (let i = 0; i < 576; i += 3) ctx.fillRect(0, i, 384, 1);
    ctx.strokeStyle = "#cca55e";
    ctx.lineWidth = 3;
    ctx.strokeRect(18, 18, 348, 540);
    ctx.fillStyle = "#fee3ad";
    ctx.textAlign = "center";
    if (side === 1) {
      ctx.translate(192, 288);
      ctx.rotate(Math.PI / 2);
      ctx.scale(1, 3.5);
      ctx.font = "bold 36px Georgia";
      ctx.fillText(book.title, 0, 12, 464);
    } else if (side === 0) {
      ctx.font = "23px Georgia";
      ctx.fillText("✦", 192, 120);
      const words = book.title.split(" ");
      let line = "",
        y = 202;
      ctx.font = "bold 39px Georgia";
      for (const word of words) {
        if (ctx.measureText(line + word).width > 300 && line) {
          ctx.fillText(line.trim(), 192, y, 300);
          line = "";
          y += 46;
          if (y > 380) break;
        }
        line += word + " ";
      }
      if (y <= 380) ctx.fillText(line, 192, y, 300);
      ctx.font = "italic 25px Georgia";
      ctx.fillText(book.author, 192, 462, 300);
    } else {
      ctx.font = "24px Georgia";
      ctx.fillText(book.publisher || book.author, 192, 230, 300);
      ctx.fillText(book.isbn || "✦", 192, 470, 300);
    }
    return new T.CanvasTexture(el);
  }
  const bytes = new Uint8Array(64 * 96 * 4);
  for (let i = 0; i < 64 * 96; i++) {
    const gold =
      [5, 6, 89, 90].includes(Math.floor(i / 64)) ||
      i % 64 === 3 ||
      i % 64 === 60;
    const rgb = gold ? "#d5b574" : color;
    for (let k = 0; k < 3; k++)
      bytes[i * 4 + k] = parseInt(rgb.slice(1 + k * 2, 3 + k * 2), 16);
    bytes[i * 4 + 3] = 255;
  }
  const texture = new T.DataTexture(bytes, 64, 96);
  texture.needsUpdate = true;
  return texture;
}
export function Volume({
  book,
  dark,
  token,
  reduce,
  freeze = false,
  removing = false,
}: {
  book: Book;
  dark: boolean;
  token: string;
  reduce: boolean;
  freeze?: boolean;
  removing?: boolean;
}) {
  const uri = useCover(book, token),
    c = palette(dark);
  const [flat, fallback] = useState(false);
  const angle = useRef(-0.45),
    tilt = useRef(0.09),
    start = useRef(0),
    zoom = useRef(1),
    distance = useRef(0);
  const redraw = useRef(() => {}),
    dispose = useRef(() => {}),
    touched = useRef(false);
  const pan = PanResponder.create({
    onStartShouldSetPanResponder: () => true,
    onPanResponderGrant: () => {
      start.current = angle.current;
      touched.current = true;
      distance.current = 0;
    },
    onPanResponderMove: (e, g) => {
      const [a, b] = e.nativeEvent.touches;
      if (a && b) {
        const d = Math.hypot(a.pageX - b.pageX, a.pageY - b.pageY);
        if (distance.current)
          zoom.current = Math.min(
            1.35,
            Math.max(0.65, (zoom.current * d) / distance.current),
          );
        distance.current = d;
      } else {
        angle.current = start.current + g.dx * 0.014;
        tilt.current = Math.max(-0.55, Math.min(0.55, g.dy * 0.008));
      }
      redraw.current();
    },
  });
  useEffect(() => () => dispose.current(), []);
  function init(gl: ExpoWebGLRenderingContext) {
    try {
      const width = gl.drawingBufferWidth,
        height = gl.drawingBufferHeight;
      const renderer = new T.WebGLRenderer({
        context: gl as unknown as WebGL2RenderingContext,
        canvas:
          gl.canvas ||
          ({
            width,
            height,
            style: {},
            addEventListener() {},
            removeEventListener() {},
          } as unknown as HTMLCanvasElement),
        antialias: true,
      });
      const scene = new T.Scene(),
        camera = new T.PerspectiveCamera(34, width / height, 0.1, 20);
      camera.position.z = 5.6;
      scene.background = new T.Color(c.well);
      const light = new T.DirectionalLight("#ffedd0", 2.3);
      light.position.set(3, 4, 5);
      const group = new T.Group();
      scene.add(
        group,
        light,
        new T.HemisphereLight("#fff6e3", "#d2ac87", 1.65),
      );
      const depth = Math.max(
        0.16,
        Math.min(0.66, (book.totalPages || 260) * 0.0013),
      );
      const maps: T.Texture[] = [0, 1, 2].map((n) => cloth(book, n));
      maps.forEach((m) => (m.colorSpace = T.SRGBColorSpace));
      const front = new T.MeshStandardMaterial({ map: maps[0] }),
        spine = new T.MeshStandardMaterial({ map: maps[1] }),
        back = new T.MeshStandardMaterial({ map: maps[2] }),
        pages = new T.MeshStandardMaterial({ color: "#eadab8" }),
        board = new T.MeshStandardMaterial({
          color: binding(book.id || book.title),
        });
      const cube = new T.BoxGeometry();
      function piece(
        x: number,
        z: number,
        w: number,
        h: number,
        d: number,
        mat: T.Material | T.Material[],
      ) {
        const m = new T.Mesh(cube, mat);
        m.scale.set(w, h, d);
        m.position.set(x, 0, z);
        group.add(m);
      }
      piece(0, 0, 1.75, 2.62, depth, pages);
      piece(0, depth / 2 + 0.022, 1.84, 2.72, 0.044, [
        board,
        board,
        board,
        board,
        front,
        board,
      ]);
      piece(0, -depth / 2 - 0.022, 1.84, 2.72, 0.044, [
        board,
        board,
        board,
        board,
        board,
        back,
      ]);
      piece(-0.91, 0, 0.06, 2.72, depth + 0.09, [
        board,
        spine,
        board,
        board,
        board,
        board,
      ]);
      let frame = 0,
        active = true,
        dead = false;
      const frost = new T.Group();
      const ice = new T.MeshPhysicalMaterial({
        color: "#bfeaff",
        transparent: true,
        opacity: 0.48,
        roughness: 0.23,
        metalness: 0.1,
        depthWrite: false,
      });
      const crystal = new T.OctahedronGeometry(1);
      const block = new T.Mesh(cube, ice);
      block.scale.set(2, 3, depth + 0.28);
      frost.add(block);
      if (freeze) {
        group.add(frost);
        for (let i = 0; i < 38; i++) {
          const shard = new T.Mesh(crystal, ice);
          shard.position.set(
            Math.sin(i * 81) * 0.96,
            Math.cos(i * 47) * 1.42,
            depth / 2 + 0.115,
          );
          shard.scale.set(
            0.038 + (i % 5) * 0.013,
            0.14 + (i % 3) * 0.061,
            0.083,
          );
          shard.rotation.z = Math.sin(i) * 0.9;
          frost.add(shard);
        }
      }
      const epoch = Date.now();
      function render() {
        frame = 0;
        if (!active || dead) return;
        const p =
          reduce || touched.current
            ? 1
            : Math.min(1, (Date.now() - epoch) / 440);
        group.rotation.set(
          tilt.current,
          angle.current + 1.95 * (1 - p) ** 2,
          0.015,
        );
        group.position.y = removing ? -p * 0.45 : 0;
        group.scale.setScalar(
          zoom.current * (removing ? 1 - 0.25 * p : 0.78 + 0.22 * p),
        );
        const progress =
          reduce || !freeze ? 1 : Math.min(1, (Date.now() - epoch) / 2400);
        if (freeze) {
          frost.scale.y = Math.max(0.001, progress);
          frost.position.y = -1.5 * (1 - progress);
          if (progress < 1) redraw.current();
        }
        renderer.render(scene, camera);
        gl.endFrameEXP();
        if (p < 1) redraw.current();
      }
      redraw.current = () => {
        if (!frame && active && !dead)
          frame = requestAnimationFrame(() => {
            try {
              render();
            } catch {
              fallback(true);
            }
          });
      };
      const sub = AppState.addEventListener("change", (state) => {
        active = state === "active";
        redraw.current();
      });
      if (uri && Platform.OS === "web")
        new T.TextureLoader().load(
          uri,
          (map) => {
            if (dead) {
              map.dispose();
              return;
            }
            map.colorSpace = T.SRGBColorSpace;
            maps.push(map);
            front.map = map;
            front.needsUpdate = true;
            redraw.current();
          },
          undefined,
          () => {},
        );
      const cancel = new AbortController();
      for (const side of ["spine", "back"] as const) {
        if (!book[side]) continue;
        api<ArrayBuffer>(
          "/library/" + book.id + "/jacket/" + side + "?rgba=true",
          token,
          undefined,
          cancel.signal,
          "bytes",
        )
          .then((buf) => {
            if (dead) return;
            const data = new DataView(buf),
              w = data.getInt32(0),
              h = data.getInt32(4);
            if (w <= 0 || h <= 0 || buf.byteLength !== 8 + w * h * 4) return;
            const tex = new T.DataTexture(
              new Uint8Array(buf, 8),
              w,
              h,
              T.RGBAFormat,
            );
            tex.colorSpace = T.SRGBColorSpace;
            tex.magFilter = T.LinearFilter;
            tex.minFilter = T.LinearFilter;
            tex.needsUpdate = true;
            const surface = side === "spine" ? spine : back;
            maps.push(tex);
            surface.map = tex;
            surface.needsUpdate = true;
            redraw.current();
          })
          .catch(() => {});
      }
      dispose.current = () => {
        cancel.abort();
        dead = true;
        sub.remove();
        cancelAnimationFrame(frame);
        crystal.dispose();
        ice.dispose();
        cube.dispose();
        maps.forEach((m) => m.dispose());
        [front, spine, back, pages, board].forEach((m) => m.dispose());
        renderer.dispose();
      };
      redraw.current();
    } catch {
      fallback(true);
    }
  }
  return (
    <View style={{ gap: 8 }}>
      <View
        {...pan.panHandlers}
        style={{
          height: 244,
          alignItems: "center",
          justifyContent: "center",
          borderRadius: 12,
          overflow: "hidden",
          backgroundColor: c.well,
        }}
      >
        {flat ? (
          <Jacket book={book} width={145} token={token} />
        ) : (
          <GLView
            key={[uri, book.spine, book.back, dark].join(":")}
            style={{ width: "100%", height: 244 }}
            onContextCreate={(gl) => {
              dispose.current();
              init(gl);
            }}
          />
        )}
      </View>
      {!flat && (
        <View style={{ flexDirection: "row", justifyContent: "center" }}>
          {["Front", "Spine", "Back", "Zoom"].map((label, i) => (
            <Pressable
              key={label}
              accessibilityRole="button"
              onPress={() => {
                touched.current = true;
                if (i === 3) zoom.current = zoom.current === 1 ? 1.27 : 1;
                else angle.current = [0, Math.PI / 2, Math.PI][i];
                redraw.current();
              }}
            >
              <Text style={{ padding: 13, color: c.body }}>{label}</Text>
            </Pressable>
          ))}
        </View>
      )}
      <Text style={{ textAlign: "center", color: c.meta, fontSize: 12 }}>
        {book.spine ? "Personal spine" : "Designed spine"} ·{" "}
        {uri ? "Cover available" : "Designed jacket"}
      </Text>
    </View>
  );
}
