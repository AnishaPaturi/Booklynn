import React, { useRef, useState, useEffect } from "react";
import {
  Platform,
  Animated,
  View,
  Text,
  Pressable,
  PanResponder,
} from "react-native";
import { palette } from "./model";
export const cast =
  "Cat Fox Mouse Rabbit Squirrel Owl Wolf Bear Frog Deer Witch Assassin Huntress Queen Sorceress Thief Dragon-rider Wizard".split(
    " ",
  );
export function Portrait({ name }: { name: string }) {
  const i = cast.indexOf(name),
    fur = [
      "#ac7857",
      "#d47437",
      "#9f9687",
      "#eee0c3",
      "#ab5937",
      "#a58965",
      "#86868b",
      "#764531",
      "#92aa68",
      "#bd875d",
      "#dea885",
      "#8a5439",
      "#c48d68",
      "#754532",
      "#edc89c",
      "#bb815f",
      "#d4a178",
      "#ab7552",
    ][i];
  const cape = ["#305546", "#833c38", "#34465c", "#725479"][i % 4];
  return (
    <View
      style={{
        width: 78,
        height: 78,
        alignSelf: "center",
        overflow: "hidden",
        backgroundColor: "#e5cea0",
        borderRadius: 39,
        borderColor: "#bb914b",
        borderWidth: 2,
      }}
    >
      <View
        style={{
          position: "absolute",
          left: 9,
          top: 10,
          width: 56,
          height: 70,
          borderRadius: 30,
          backgroundColor: cape,
        }}
      />
      {[0, 1].map((n) => (
        <View
          key={n}
          style={{
            position: "absolute",
            backgroundColor: i < 10 ? fur : cape,
            top: i === 3 ? 0 : 9,
            left: 14 + n * 29,
            width: 17,
            height: i === 3 ? 34 : 22,
            borderRadius: [0, 1, 6].includes(i) ? 3 : 12,
            transform: [{ rotate: n ? "22deg" : "-22deg" }],
          }}
        />
      ))}
      <View
        style={{
          position: "absolute",
          top: 20,
          left: 14,
          width: 46,
          height: 40,
          borderRadius: 21,
          backgroundColor: fur,
        }}
      />
      {[0, 1].map((n) => (
        <View
          key={n}
          style={{
            position: "absolute",
            top: 33,
            left: 22 + n * 19,
            width: 11,
            height: 12,
            borderRadius: 7,
            backgroundColor: "#301e1a",
            borderWidth: 2,
            borderColor: "#f5dcaf",
          }}
        />
      ))}
      <View
        style={{
          position: "absolute",
          top: 45,
          left: 34,
          width: 7,
          height: 4,
          backgroundColor: "#532820",
          borderRadius: 4,
        }}
      />
      <Text
        style={{
          position: "absolute",
          top: i < 10 ? 54 : -1,
          alignSelf: "center",
          color: "#ffd880",
          fontSize: 19,
        }}
      >
        {
          [
            "✧",
            "✦",
            "❖",
            "♢",
            "✥",
            "☽",
            "✵",
            "♛",
            "☼",
            "✤",
            "☽",
            "♦",
            "➶",
            "♛",
            "✧",
            "♠",
            "✵",
            "★",
          ][i]
        }
      </Text>
    </View>
  );
}
export function Avatars({
  value,
  set,
  dark,
  reduce,
}: {
  value: string;
  set: (v: string) => void;
  dark: boolean;
  reduce: boolean;
}) {
  const first = Math.max(0, cast.indexOf(value)),
    pos = useRef(
      new Animated.ValueXY({
        x: (first % 5) * 100,
        y: Math.floor(first / 5) * 100,
      }),
    ).current;
  const start = useRef({ x: 0, y: 0 }),
    current = useRef({ x: 0, y: 0 }),
    [focus, label] = useState(first);
  function nearest(x: number, y: number) {
    return Math.min(
      17,
      Math.max(0, Math.min(4, Math.round(x / 100))) +
        Math.max(0, Math.min(3, Math.round(y / 100))) * 5,
    );
  }
  function snap(i: number) {
    const point = { x: (i % 5) * 100, y: Math.floor(i / 5) * 100 };
    pos.stopAnimation();
    label(i);
    set(cast[i]);
    if (reduce) pos.setValue(point);
    else
      Animated.spring(pos, {
        toValue: point,
        overshootClamping: true,
        useNativeDriver: false,
      }).start();
  }
  useEffect(() => {
    if (Platform.OS !== "web") return;
    function keys(e: KeyboardEvent) {
      const offset = (
        { ArrowLeft: -1, ArrowRight: 1, ArrowUp: -5, ArrowDown: 5 } as Record<
          string,
          number
        >
      )[e.key];
      if (offset) {
        e.preventDefault();
        snap(Math.min(17, Math.max(0, focus + offset)));
      }
    }
    window.addEventListener("keydown", keys);
    return () => window.removeEventListener("keydown", keys);
  });
  const pan = PanResponder.create({
    onMoveShouldSetPanResponderCapture: (_, g) => Math.hypot(g.dx, g.dy) > 6,
    onPanResponderGrant: () =>
      pos.stopAnimation((p) => {
        start.current = current.current = p;
      }),
    onPanResponderMove: (_, g) => {
      const x = start.current.x - g.dx,
        y = start.current.y - g.dy;
      pos.setValue({ x, y });
      current.current = { x, y };
      label(nearest(x, y));
    },
    onPanResponderRelease: (_, g) =>
      snap(
        nearest(current.current.x - g.vx * 85, current.current.y - g.vy * 85),
      ),
    onPanResponderTerminate: () =>
      snap(nearest(current.current.x, current.current.y)),
  });
  const c = palette(dark);
  return (
    <View>
      <View
        {...pan.panHandlers}
        style={{
          height: 285,
          overflow: "hidden",
          backgroundColor: c.well,
          borderRadius: 20,
        }}
      >
        {cast.map((name, i) => {
          const x = Animated.subtract((i % 5) * 100, pos.x),
            y = Animated.subtract(Math.floor(i / 5) * 100, pos.y);
          const scale = Animated.add(
            Animated.multiply(x, x),
            Animated.multiply(y, y),
          ).interpolate({
            inputRange: [0, 10000, 40000],
            outputRange: [1.35, 0.88, 0.56],
            extrapolate: "clamp",
          });
          return (
            <Animated.View
              key={name}
              style={{
                position: "absolute",
                top: "50%",
                left: "50%",
                marginLeft: -39,
                marginTop: -39,
                transform: [{ translateX: x }, { translateY: y }, { scale }],
              }}
            >
              <Pressable
                accessibilityRole="button"
                accessibilityLabel={name}
                onPress={() => snap(i)}
              >
                <Portrait name={name} />
              </Pressable>
            </Animated.View>
          );
        })}
      </View>
      <View
        style={{
          flexDirection: "row",
          alignItems: "center",
          justifyContent: "space-evenly",
        }}
      >
        {[-1, 0, 1].map((v) =>
          v ? (
            <Pressable
              key={v}
              accessibilityRole="button"
              accessibilityLabel={v < 0 ? "Previous" : "Next"}
              onPress={() => snap((focus + v + 18) % 18)}
            >
              <Text style={{ color: c.body, fontSize: 32, padding: 8 }}>
                {v < 0 ? "‹" : "›"}
              </Text>
            </Pressable>
          ) : (
            <Text key={0} style={{ color: c.ink, fontSize: 22 }}>
              {cast[focus]}
            </Text>
          ),
        )}
      </View>
    </View>
  );
}
