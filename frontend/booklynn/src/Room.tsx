import { sculpt, type Figure } from "./library/rig";
import React, { useRef, useState, useEffect } from "react";
import { View, Text, PanResponder, AppState } from "react-native";
import { GLView, ExpoWebGLRenderingContext } from "expo-gl";
import * as T from "three";
import { Answers, choices, placements, palette } from "./model";
export function Room({
  a,
  dark,
  splash = false,
  reduce,
  move,
  volumes,
  openBook,
  figure,
  capture,
  focus = false,
}: {
  capture?: (uri: string) => void;
  figure?: Figure;
  focus?: boolean;
  a: Answers;
  dark: boolean;
  splash?: boolean;
  reduce: boolean;
  volumes?: { id: string; color: string }[];
  openBook?: (id: string) => void;
  move?: (slot: string) => void;
}) {
  const live = useRef({
    a,
    dark,
    splash,
    reduce,
    move,
    volumes,
    openBook,
    figure,
    focus,
  });
  live.current = {
    a,
    dark,
    splash,
    reduce,
    move,
    volumes,
    openBook,
    figure,
    focus,
  };
  const pick = useRef((x: number, y: number) => {}),
    size = useRef({ width: 1, height: 1 }),
    pinch = useRef(0),
    zoom = useRef(1);
  const draw = useRef(() => {}),
    dispose = useRef(() => {}),
    angle = useRef(0),
    bounce = useRef(0);
  const [failed, fail] = useState(false);
  const pan = useRef(
    PanResponder.create({
      onStartShouldSetPanResponder: () => true,
      onMoveShouldSetPanResponder: () => true,
      onPanResponderGrant: () => {
        pinch.current = 0;
        bounce.current = Date.now();
        draw.current();
      },
      onPanResponderRelease: (e, g) => {
        if (
          !pinch.current &&
          Math.hypot(g.dx, g.dy) < 7 &&
          Date.now() - bounce.current < 420
        )
          pick.current(e.nativeEvent.locationX, e.nativeEvent.locationY);
      },
      onPanResponderMove: (e, g) => {
        const [first, second] = e.nativeEvent.touches;
        if (first && second) {
          const d = Math.hypot(
            first.pageX - second.pageX,
            first.pageY - second.pageY,
          );
          if (pinch.current)
            zoom.current = Math.max(
              0.8,
              Math.min(1.5, (zoom.current * d) / pinch.current),
            );
          pinch.current = d;
          draw.current();
          return;
        }
        const p = live.current;
        if (p.move && p.a.plant !== "Remove")
          p.move(String(Math.max(0, Math.min(2, Math.round(1 + g.dx / 70)))));
        else angle.current = Math.max(-0.38, Math.min(0.38, g.dx / 400));
        draw.current();
      },
    }),
  ).current;
  useEffect(() => {
    draw.current();
  }, [a, dark, splash, reduce, volumes, figure, focus]);
  useEffect(() => () => dispose.current(), []);
  function init(gl: ExpoWebGLRenderingContext) {
    try {
      const w = gl.drawingBufferWidth,
        h = gl.drawingBufferHeight;
      const renderer = new T.WebGLRenderer({
        context: gl as unknown as WebGL2RenderingContext,
        canvas:
          gl.canvas ||
          ({
            width: w,
            height: h,
            style: {},
            addEventListener() {},
            removeEventListener() {},
          } as unknown as HTMLCanvasElement),
        antialias: true,
      });
      const scene = new T.Scene(),
        camera = new T.PerspectiveCamera(34, w / h, 0.1, 40);
      const cube = new T.BoxGeometry(),
        ball = new T.SphereGeometry(0.5, 14, 10),
        mats = new Map<string, T.MeshStandardMaterial>();
      const room = new T.Group(),
        cover = new T.Group(),
        pet = new T.Group();
      scene.add(room);
      room.add(cover, pet);
      const sun = new T.DirectionalLight();
      sun.position.set(-3, 5, 6);
      scene.add(sun, new T.HemisphereLight(0xfff3de, 0xb58b77, 1.5));
      function part(
        x: number,
        y: number,
        z: number,
        width: number,
        height: number,
        depth: number,
        color: string,
        round = false,
        parent = room,
      ) {
        if (!mats.has(color))
          mats.set(
            color,
            new T.MeshStandardMaterial({ color, roughness: 0.72 }),
          );
        const m = new T.Mesh(round ? ball : cube, mats.get(color));
        m.position.set(x, y, z);
        m.scale.set(width, height, depth);
        parent.add(m);
        return m;
      }
      pick.current = (x, y) => {
        const ray = new T.Raycaster();
        ray.setFromCamera(
          new T.Vector2(
            (2 * x) / size.current.width - 1,
            1 - (2 * y) / size.current.height,
          ),
          camera,
        );
        const hit = ray
          .intersectObjects(room.children, true)
          .find((h) => h.object.userData.book);
        if (hit) live.current.openBook?.(hit.object.userData.book);
      };
      const motion = new Map<
        string,
        { group: T.Group; from: number; to: number }
      >();
      let changed = 0;
      let captured = false;
      let key = "",
        start = Date.now(),
        frame = 0,
        active = true;
      function render() {
        frame = 0;
        if (!active) return;
        const { a, dark, splash, reduce } = live.current,
          c = palette(dark);
        const signature = JSON.stringify([
          a.room,
          a.season,
          a.wall,
          a.wood,
          a.goal,
          live.current.volumes,
          live.current.figure,
          a.pet,
          a.plant,
          a.slot,
          a.decor,
          dark,
          splash,
        ]);
        if (key !== signature) {
          key = signature;
          mats.forEach((m) => m.dispose());
          const previous = new Map(
            Array.from(motion, ([id, m]) => [id, m.group.position.x]),
          );
          motion.clear();
          changed = Date.now();
          mats.clear();
          room.clear();
          cover.clear();
          pet.clear();
          room.add(cover, pet);
          scene.background = new T.Color(c.bg);
          const brass = "#d1a45a",
            red = "#792d27",
            ink = "#31211b",
            cream = "#f7e5bc";
          const wood =
            a.wood === "Mahogany"
              ? "#552621"
              : a.wood === "Antique oak"
                ? "#af7746"
                : c.wood;
          if (splash) {
            part(0, 0, 0, 1.8, 2.4, 0.23, cream);
            part(0, 0, -0.15, 1.92, 2.52, 0.1, red);
            cover.position.set(-0.96, 0, 0.16);
            part(0.96, 0, 0, 1.92, 2.52, 0.1, red, false, cover);
            for (const sign of [-1, 1]) {
              part(
                0.96 + sign * 0.8,
                0,
                0.06,
                0.025,
                2.22,
                0.02,
                brass,
                false,
                cover,
              );
              part(
                0.96,
                sign * 1.1,
                0.06,
                1.6,
                0.025,
                0.02,
                brass,
                false,
                cover,
              );
            }
            part(
              0.96,
              0,
              0.07,
              0.6,
              0.6,
              0.03,
              brass,
              false,
              cover,
            ).rotation.z = 0.785;
          } else {
            const wall =
              ["#c7ac85", "#ebe0c9", "#415649", "#77423b", "#a39a89"][
                choices[8][1].indexOf(a.wall)
              ] || "#b39978";
            const sky =
              ["#adc6ae", "#8ab8c3", "#db8953", "#d9e4eb"][
                choices[6][1].indexOf(a.season)
              ] || cream;
            part(0, 0, -0.92, 15, 8, 0.1, wall);
            part(0, -1.73, 0, 15, 0.15, 6, wood);
            const side = a.room === "Classic Study" ? -1 : 1;
            part(2.94 * side, 0.28, -0.78, 1.1, 2.54, 0.12, wood);
            for (const x of [-0.24, 0.24])
              for (const y of [-0.57, 0.57])
                part(2.94 * side + x, 0.28 + y, -0.7, 0.43, 1.07, 0.06, sky);
            if (a.room === "Classic Study") {
              part(-2.9, -0.12, 0.25, 0.18, 1.74, 0.18, brass);
              part(-2.9, 0.85, 0.25, 0.65, 0.47, 0.65, "#b7895d");
            }
            part(0, 0.22, -0.55, 4.55, 3, 0.18, ink);
            for (const x of [-2.22, 2.22])
              part(x, 0.22, 0, 0.16, 3, 0.91, wood);
            for (const y of [-1.28, -0.32, 0.64, 1.6]) {
              part(0, y, 0, 4.68, 0.13, 1.06, wood);
              part(0, y - 0.044, 0.532, 4.62, 0.018, 0.014, "#4a2e1b");
              part(0, y + 0.035, 0.54, 4.64, 0.015, 0.02, brass);
            }
            let left = -2.09;
            for (
              let i = 0;
              i <
              Math.min(
                19,
                live.current.volumes?.length ?? Number(a.goal || 12),
              );
              i++
            ) {
              const height = 0.51 + ((i * 7) % 9) * 0.032,
                width = 0.164 + (i % 3) * 0.035;
              const x = left + width / 2;
              left += width + 0.007;
              const book = new T.Group();
              book.position.x = x;
              room.add(book);
              const id = live.current.volumes?.[i].id;
              if (id)
                motion.set(id, {
                  group: book,
                  to: x,
                  from: previous.get(id) ?? x,
                });
              const item = part(
                0,
                0.71 + height / 2,
                0.08,
                width,
                height,
                0.64,
                live.current.volumes?.[i].color ??
                  [red, "#41584a", "#93653e", "#344251", "#b09059"][i % 5],
                false,
                book,
              );
              item.userData.book = live.current.volumes?.[i].id;
              for (const y of [0.79, 0.84, 0.71 + height - 0.09])
                part(0, y, 0.41, width, 0.014, 0.02, brass, false, book);
            }
            function plant(x: number, y: number, tall = false, z = 0.1) {
              part(x, y + 0.14, z, 0.37, 0.28, 0.36, "#ac593e");
              for (let i = -2; i <= 2; i++)
                part(
                  x + i * 0.083,
                  y + 0.4,
                  z,
                  0.13,
                  tall ? 0.68 : 0.42,
                  0.17,
                  i % 2 ? "#627642" : "#355337",
                  true,
                ).rotation.z = -i * 0.46;
            }
            if (a.room === "Botanical Retreat")
              for (const x of [-2.78, 2.78]) plant(x, -1.64, true);
            if (
              a.room !== "Minimal Reading Room" &&
              a.room !== "Botanical Retreat"
            )
              part(-2.86 * side, -0.98, 0, 0.78, 1.31, 0.8, wood);
            if (a.plant && a.plant !== "Remove")
              plant(
                (Number(a.slot) - 1) * 1.75,
                -1.64,
                a.plant === "Olive",
                0.91,
              );
            if (live.current.figure)
              room.add(sculpt(live.current.figure, cube, ball, mats));
            for (const { x, shelf, id } of placements(a.decor)) {
              const f = live.current.figure;
              if (
                f &&
                shelf === (f.row === "middle" ? 0 : 1) &&
                Math.abs(x - f.x / 100) < 0.7
              )
                continue;
              const y = -0.25 - 0.96 * shelf;
              if (id === "Plant") plant(x, y);
              else if (id.startsWith("The ")) {
                part(
                  x,
                  y + 0.24,
                  0,
                  0.39,
                  0.48,
                  0.38,
                  id === "The Reader" ? red : "#344251",
                );
                part(x, y + 0.6, 0, 0.35, 0.35, 0.35, "#d19c78", true);
                part(x, y + 0.72, 0, 0.39, 0.19, 0.39, ink, true);
                for (const d of [-1, 1])
                  part(
                    x + d * 0.075,
                    y + 0.58,
                    0.17,
                    0.038,
                    0.05,
                    0.04,
                    ink,
                    true,
                  );
                if (id === "The Reader")
                  for (const d of [-1, 1])
                    part(
                      x + d * 0.12,
                      y + 0.33,
                      0.26,
                      0.26,
                      0.29,
                      0.06,
                      cream,
                    ).rotation.y = -d * 0.35;
                else {
                  part(x + 0.27, y + 0.36, 0.2, 0.18, 0.22, 0.16, "#ffcb56");
                  part(x + 0.27, y + 0.5, 0.2, 0.23, 0.05, 0.19, brass);
                }
              } else if (id === "Fairy lights")
                for (let j = -3; j <= 3; j++)
                  part(
                    x + j * 0.12,
                    y + 0.55 + j * j * 0.02,
                    0,
                    0.1,
                    0.1,
                    0.1,
                    "#ffdd74",
                    true,
                  );
              else if (id === "Bookends")
                for (const d of [-1, 1])
                  part(x + d * 0.24, y + 0.25, 0, 0.12, 0.5, 0.4, brass);
              else if (id === "Photo frame") {
                part(x, y + 0.32, 0, 0.55, 0.64, 0.13, brass);
                part(x, y + 0.32, 0.08, 0.43, 0.52, 0.05, sky);
              } else if (id === "Candle") {
                part(x, y + 0.21, 0, 0.24, 0.42, 0.24, cream);
                part(x, y + 0.5, 0, 0.1, 0.19, 0.1, "#ffb638", true);
              } else part(x, y + 0.28, 0, 0.56, 0.56, 0.56, brass, true);
            }
            if (a.pet && a.pet !== "No Companion") {
              const fur =
                a.pet === "Rabbit"
                  ? cream
                  : a.pet === "Dog"
                    ? "#ad7040"
                    : "#62534b";
              part(0, 0.22, 0, 0.53, 0.53, 0.47, fur, true, pet);
              part(0, 0.59, 0, 0.56, 0.49, 0.46, fur, true, pet);
              for (const d of [-1, 1]) {
                part(
                  d * 0.19,
                  a.pet === "Dog" ? 0.56 : 0.81,
                  0,
                  0.17,
                  a.pet === "Rabbit" ? 0.52 : 0.29,
                  0.18,
                  fur,
                  true,
                  pet,
                ).rotation.z = -d * 0.32;
                part(d * 0.11, 0.6, 0.22, 0.055, 0.07, 0.05, ink, true, pet);
              }
              part(0, 0.51, 0.23, 0.07, 0.04, 0.04, ink, true, pet);
            }
          }
        }
        const elapsed = Date.now() - start,
          hop = Date.now() - bounce.current;
        sun.color.set(
          a.light === "Cool"
            ? "#c0dfff"
            : a.light === "Neutral"
              ? "#fff"
              : "#ffdfaa",
        );
        sun.intensity = a.light === "Off" ? 0 : Number(a.power || 0) * 0.027;
        cover.rotation.y =
          -2.76 *
          (reduce ? 1 : Math.min(1, Math.max(0, (elapsed - 500) / 800)));
        room.rotation.y = splash ? -0.29 : angle.current;
        room.position.x = splash ? -0.32 * cover.rotation.y : 0;
        pet.position.set(
          -1.2,
          -1.63 +
            (!reduce && hop < 440 ? 0.17 * Math.sin((hop / 440) * Math.PI) : 0),
          1.01,
        );
        camera.position.set(
          0,
          1.1,
          Math.max(7.05, (10.4 * h) / w) +
            (reduce ? 0 : Math.max(0, 1 - elapsed / 1000)),
        );
        camera.zoom = zoom.current;
        camera.updateProjectionMatrix();
        camera.lookAt(0, 0, 0);
        if (capture) {
          camera.position.set(0, 0.1, Math.max(5.7, (8.4 * h) / w));
          camera.lookAt(0, 0.1, 0);
        }
        if (live.current.focus && live.current.figure) {
          const f = live.current.figure;
          const target = new T.Vector3(
            f.x / 100,
            (f.row === "middle" ? -0.254 : -1.214) +
              (f.pose === "edge" ? 0.15 : 0.32),
            f.pose === "edge" ? 0.47 : 0,
          ).applyEuler(room.rotation);
          camera.position
            .copy(target)
            .add(new T.Vector3(0, 0.36, Math.max(2.15, (2.6 * h) / w)));
          camera.lookAt(target);
        }
        const t = reduce ? 1 : Math.min(1, (Date.now() - changed) / 620);
        for (const { group, from, to } of motion.values()) {
          group.position.x = from + (to - from) * t * t * (3 - 2 * t);
          group.position.z =
            from === to ? 0 : Math.sin(Math.PI * t) * (from < to ? 0.75 : 1.52);
          if (t < 1 && from !== to) draw.current();
        }
        renderer.render(scene, camera);
        if (capture && !captured) {
          captured = true;
          if (typeof document !== "undefined") {
            const canvas = gl.canvas as HTMLCanvasElement;
            capture(canvas.toDataURL("image/png"));
          } else {
            void GLView.takeSnapshotAsync(gl, { format: "png", flip: true })
              .then((result) =>
                typeof result.uri === "string"
                  ? capture(result.uri)
                  : fail(true),
              )
              .catch(() => fail(true));
          }
        }
        gl.endFrameEXP();
        if (!reduce && (elapsed < 1350 || hop < 450)) draw.current();
      }
      draw.current = () => {
        if (!frame && active)
          frame = requestAnimationFrame(() => {
            try {
              render();
            } catch {
              fail(true);
            }
          });
      };
      const sub = AppState.addEventListener("change", (s) => {
        active = s === "active";
        draw.current();
      });
      dispose.current = () => {
        active = false;
        sub.remove();
        cancelAnimationFrame(frame);
        cube.dispose();
        ball.dispose();
        mats.forEach((m) => m.dispose());
        renderer.dispose();
      };
      draw.current();
    } catch {
      fail(true);
    }
  }
  return (
    <View
      style={{
        height: 255,
        borderRadius: 16,
        overflow: "hidden",
        justifyContent: "center",
      }}
      onLayout={(e) => {
        size.current = e.nativeEvent.layout;
      }}
      {...pan.panHandlers}
    >
      {failed ? (
        <Text style={{ color: palette(dark).body, textAlign: "center" }}>
          Booklynn · {a.room} · {a.season}
        </Text>
      ) : (
        <GLView style={{ flex: 1 }} onContextCreate={init} />
      )}
      {!splash && (
        <Text
          numberOfLines={1}
          style={{
            position: "absolute",
            bottom: 5,
            alignSelf: "center",
            maxWidth: "88%",
            backgroundColor: "#D8B575",
            color: "#352317",
            paddingHorizontal: 18,
            paddingVertical: 4,
            borderRadius: 4,
          }}
        >
          {a.name}
        </Text>
      )}
    </View>
  );
}
