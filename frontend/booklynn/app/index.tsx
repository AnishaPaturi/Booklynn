import React, { useEffect, useRef, useState } from "react";
import {
  View,
  Text,
  TextInput,
  Pressable,
  ScrollView,
  Platform,
  useColorScheme,
  BackHandler,
  KeyboardAvoidingView,
} from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { GestureHandlerRootView } from "react-native-gesture-handler";
import Animated, { FadeIn, useReducedMotion } from "react-native-reanimated";
import Slider from "@react-native-community/slider";
import * as Secure from "expo-secure-store";
import { useFonts } from "expo-font";
import { Newsreader_600SemiBold } from "@expo-google-fonts/newsreader/600SemiBold";
import { Newsreader_400Regular_Italic } from "@expo-google-fonts/newsreader/400Regular_Italic";
import { Inter_400Regular } from "@expo-google-fonts/inter/400Regular";
import { IBMPlexMono_500Medium } from "@expo-google-fonts/ibm-plex-mono/500Medium";
import { Catalogue } from "../src/Catalogue";
import { Room } from "../src/Room";
import { Portrait, Avatars } from "../src/Avatars";
import {
  api,
  restore,
  remember,
  schedule,
  pending,
  OfflineError,
} from "../src/api";
import {
  Answers,
  State,
  defaults,
  choices,
  steps,
  advance,
  previous,
  palette,
  toggle,
} from "../src/model";

type Page =
  | "splash"
  | "landing"
  | "register"
  | "login"
  | "recover"
  | "setup"
  | "home"
  | "retry";
type User = { displayName: string; email: string; id: string };
const initial: State = { step: 1, answers: {}, complete: false, revision: 0 };
export default function Index() {
  const [fonts] = useFonts({
    Title: Newsreader_600SemiBold,
    Italic: Newsreader_400Regular_Italic,
    Body: Inter_400Regular,
    Mono: IBMPlexMono_500Medium,
  });
  const family = (n: string) => (fonts ? n : undefined);
  const reduce = useReducedMotion(),
    scheme = useColorScheme();
  const [dark, theme] = useState(scheme === "dark"),
    c = palette(dark);
  const [page, go] = useState<Page>("splash"),
    [state, save] = useState(initial),
    [a, draft] = useState<Answers>(defaults),
    [f, form] = useState<Answers>({});
  const [token, session] = useState(""),
    [error, notice] = useState(""),
    [busy, working] = useState(false),
    [visible, show] = useState(false);
  const [books, library] = useState<{ id: string; title: string }[]>([]),
    [handle, availability] = useState("");
  function toggleTheme() {
    theme(!dark);
    const mode = dark ? "light" : "dark";
    if (Platform.OS === "web") localStorage.setItem("booklynn.theme", mode);
    else void Secure.setItemAsync("booklynn.theme", mode).catch(() => {});
  }
  const owner = useRef(""),
    [queued, queue] = useState<State>();
  const lock = useRef(false),
    scroll = useRef<ScrollView>(null);
  const setup = page === "setup",
    home = page === "home",
    landing = page === "landing",
    splash = page === "splash",
    register = page === "register",
    reset = page === "recover",
    n = state.step;
  const change = (k: string, v: string) => draft((old) => ({ ...old, [k]: v }));
  function route(p: Page) {
    go(p);
    notice("");
    form({});
    show(false);
  }
  async function run(task: () => Promise<void>) {
    if (lock.current) return;
    lock.current = true;
    working(true);
    notice("");
    try {
      await task();
    } catch (e) {
      const msg = e instanceof Error ? e.message : "Try again.";
      if (page === "splash" && !token) go("retry");
      if (msg.startsWith("Session expired")) {
        if (!token && Platform.OS === "web")
          localStorage.removeItem("booklynn.session");
        await clear();
        go("login");
      }
      notice(msg);
    } finally {
      lock.current = false;
      working(false);
    }
  }
  async function clear() {
    const id = owner.current;
    owner.current = "";
    queue(undefined);
    await pending(id, null).catch(() => {});
    session("");
    save(initial);
    draft(defaults);
    form({});
    library([]);
    go("landing");
    if (Platform.OS !== "web" || token === (await restore()))
      await remember("");
  }
  async function load(t: string) {
    const user = await api<User>("/users/me", t);
    owner.current = user.id;
    let result = await api<State>("/setup", t);
    const saved = await pending(user.id);
    if (saved) {
      if (saved.revision === result.revision && !result.complete)
        result = await api<State>("/setup", t, saved);
      else notice("Showing the latest saved progress from your account.");
      await pending(user.id, null);
    }
    queue(undefined);
    apply(result, t, user.displayName || user.email);
  }
  function apply(s: State, t: string, display: string) {
    save(s);
    draft(s.revision ? s.answers : { ...defaults, display });
    go(s.complete ? "home" : "setup");
    if (s.complete)
      api<{ id: string; title: string }[]>("/books", t)
        .then(async (items) => {
          if (t === (await restore())) library(items);
        })
        .catch(() => {});
  }
  useEffect(() => {
    let live = true;
    const pref =
      Platform.OS === "web"
        ? Promise.resolve(localStorage.getItem("booklynn.theme"))
        : Secure.getItemAsync("booklynn.theme");
    void pref
      .then((v) => {
        if (live && v) theme(v === "dark");
      })
      .catch(() => {});
    const syncTabs = (e: StorageEvent) => {
      if (e.key === "booklynn.session") window.location.reload();
    };
    if (Platform.OS === "web") window.addEventListener("storage", syncTabs);
    if (Platform.OS === "web" && "serviceWorker" in navigator && !__DEV__)
      navigator.serviceWorker.register("/sw.js").catch(() => {});
    const timeout = setTimeout(
      () => {
        if (live)
          void run(async () => {
            const t = await restore();
            if (!t) {
              go("landing");
              return;
            }
            session(t);
            go("retry");
            await load(t);
          });
      },
      reduce ? 250 : 2000,
    );
    return () => {
      live = false;
      clearTimeout(timeout);
      if (Platform.OS === "web")
        window.removeEventListener("storage", syncTabs);
    };
    // Run only once for startup, even as loading state changes.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
  useEffect(() => {
    scroll.current?.scrollTo({ y: 0, animated: false });
  }, [n, page]);
  useEffect(() => {
    availability("");
    if (
      !setup ||
      n !== 21 ||
      !a.username ||
      !/^[a-z0-9_]{3,24}$/.test(a.username)
    )
      return;
    let live = true;
    const timer = setTimeout(
      () =>
        api<boolean>("/setup/available?name=" + a.username, token)
          .then(
            (ok) =>
              live && availability(ok ? "Available" : "Username unavailable"),
          )
          .catch(() => live && availability("Unable to check.")),
      350,
    );
    return () => {
      live = false;
      clearTimeout(timer);
    };
  }, [setup, n, a.username, token]);
  function submit() {
    void run(async () => {
      const email = f.email?.trim(),
        password = f.password || "";
      if (!reset && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email || ""))
        throw Error("Enter a valid email address.");
      if (
        !password.trim() ||
        ((register || reset) &&
          (password.trim().length < 8 ||
            encodeURIComponent(password).replace(/%../g, "x").length > 72 ||
            password !== password.trim()))
      )
        throw Error(
          "Check your password length and remove surrounding spaces.",
        );
      if ((register || reset) && password !== f.confirm)
        throw Error("Passwords must match.");
      if (reset) {
        const result = await api<{ email: string }>("/auth/recover", "", {
          password,
          code: f.code?.trim(),
        });
        route("login");
        form({ email: result.email });
        notice("Password updated. Sign in to continue.");
        return;
      }
      if (register) {
        if (!f.display?.trim() || !f.terms)
          throw Error(
            "Enter your name and accept the terms and privacy policy.",
          );
        await api("/users/register", "", {
          email,
          password,
          displayName: f.display.trim(),
        });
        go("login");
      }
      const id =
        Platform.OS === "web"
          ? (
              await api<{ session: string }>("/browser/login", "", {
                email,
                password,
              })
            ).session
          : (
              await api<{ accessToken: string }>("/auth/login", "", {
                email,
                password,
              })
            ).accessToken;
      form({});
      show(false);
      session(id);
      go("retry");
      await remember(id);
      await load(id);
    });
  }
  function persist(next: State) {
    void run(async () => {
      let result: State;
      try {
        result = await api<State>("/setup", token, next);
      } catch (e) {
        if (e instanceof OfflineError) {
          await pending(owner.current, next);
          queue(next);
          throw Error("Offline. Your save will retry when you reconnect.");
        }
        queue(undefined);
        await pending(owner.current, null);
        throw e;
      }
      queue(undefined);
      await pending(owner.current, null);
      apply(result, token, a.display);
      if (n === 18 && next.step > 18) await schedule(next.answers);
    });
  }
  useEffect(() => {
    if (!queued || !setup || busy) return;
    const retry = () => persist(queued);
    const timer = setTimeout(retry, 10000);
    if (Platform.OS === "web") window.addEventListener("online", retry);
    return () => {
      clearTimeout(timer);
      if (Platform.OS === "web") window.removeEventListener("online", retry);
    };
  });
  function forward(skip = false) {
    try {
      persist(
        advance(
          state,
          {
            ...a,
            schemaVersion: "1",
            zone: Intl.DateTimeFormat().resolvedOptions().timeZone,
          },
          skip,
        ),
      );
    } catch (e) {
      notice((e as Error).message);
    }
  }
  function back() {
    if (queued) return;
    if (setup && n > 1) persist({ ...state, step: previous(state) });
    else if (!token) route(reset ? "login" : "landing");
  }
  useEffect(() => {
    const sub = BackHandler.addEventListener("hardwareBackPress", () => {
      if (busy) return true;
      if ((setup && n > 1) || register || reset || page === "login") {
        back();
        return true;
      }
      return false;
    });
    return () => sub.remove();
  });
  const text = (v: string, kind = "Body", size = 15) => (
    <Text
      style={{
        fontFamily: family(kind),
        fontSize: size,
        textAlign: "center",
        color: kind === "Mono" ? c.meta : kind === "Title" ? c.ink : c.body,
        lineHeight: size * 1.29,
      }}
    >
      {v}
    </Text>
  );
  function button(
    label: string,
    fn: () => void,
    mode = "plain",
    selected = false,
  ) {
    const solid = mode === "main" || selected;
    return (
      <Pressable
        key={label}
        accessibilityRole="button"
        accessibilityState={{ selected, disabled: busy }}
        disabled={busy}
        onPress={fn}
        style={({ pressed }) => ({
          minHeight: 46,
          justifyContent: "center",
          paddingHorizontal: 15,
          paddingVertical: 11,
          borderRadius: 12,
          backgroundColor: solid
            ? c.accent
            : mode === "chip"
              ? c.paper
              : "transparent",
          borderWidth: mode === "chip" ? 1 : 0,
          borderColor: selected ? c.brass : c.line,
          opacity: pressed || busy ? 0.65 : 1,
        })}
      >
        <Text
          style={{
            fontSize: 15,
            fontFamily: family("Body"),
            textAlign: "center",
            color: solid ? "#fffaf1" : c.body,
          }}
        >
          {label}
        </Text>
      </Pressable>
    );
  }
  function field(k: string, label: string, max = 100, secret = false) {
    const data = setup ? a : f;
    return (
      <View key={k} style={{ gap: 5 }}>
        <Text style={{ color: c.body, fontFamily: family("Body") }}>
          {label}
        </Text>
        <TextInput
          accessibilityLabel={label}
          autoCapitalize="none"
          autoCorrect={false}
          keyboardType={k === "email" ? "email-address" : "default"}
          editable={!busy}
          secureTextEntry={secret && !visible}
          value={data[k] || ""}
          maxLength={max}
          onChangeText={(v) =>
            setup
              ? draft((old) => ({
                  ...old,
                  [k]: v,
                  ...(["title", "isbn", "author"].includes(k)
                    ? { edition: "" }
                    : {}),
                }))
              : form((old) => ({ ...old, [k]: v }))
          }
          style={{
            fontFamily: family("Body"),
            backgroundColor: c.paper,
            borderColor: c.line,
            borderWidth: 1,
            padding: 13,
            color: c.ink,
            borderRadius: 10,
            fontSize: 16,
          }}
        />
      </View>
    );
  }
  const row = {
    flexDirection: "row",
    flexWrap: "wrap",
    alignItems: "center",
    justifyContent: "center",
    gap: 8,
  } as const;
  const scene = (
    <Room
      a={
        landing
          ? { ...defaults, decor: "Plant|Candle|Photo frame|The Reader" }
          : a
      }
      dark={dark}
      splash={splash}
      reduce={reduce}
      move={setup && n === 12 ? (v) => change("slot", v) : undefined}
    />
  );
  function content() {
    const [key, list] = choices[n] || ["", []];
    const goal = Number(a.goal || 24),
      week = Number(a.week || 3);
    return (
      <>
        {n <= 14 && scene}
        {n === 1 &&
          text("Let’s make a little space for your stories.", "Italic", 22)}
        {n === 3 && (
          <>
            <View style={row}>
              {button(
                "−",
                () => change("goal", String(Math.max(1, goal - 1))),
                "chip",
              )}
              {text(goal + " books", "Title", 29)}
              {button(
                "+",
                () => change("goal", String(Math.min(365, goal + 1))),
                "chip",
              )}
            </View>
            <Slider
              accessibilityLabel="Annual books"
              minimumValue={1}
              maximumValue={365}
              step={1}
              value={goal}
              onValueChange={(v) => change("goal", String(v))}
              minimumTrackTintColor={c.accent}
              thumbTintColor={c.brass}
            />
            <View style={row}>
              {[12, 24, 50, 100].map((v) =>
                button(
                  String(v),
                  () => change("goal", String(v)),
                  "chip",
                  goal === v,
                ),
              )}
            </View>
          </>
        )}
        {(n === 3 || n === 4) &&
          text(
            (goal / 12).toFixed(1) +
              " books per month · " +
              (goal / 52).toFixed(2) +
              " per week\nAbout " +
              (365 / goal).toFixed(1) +
              " days for each book.",
            "Italic",
            21,
          )}
        {n === 11 && text("Tap again to remove an object.")}
        {n === 12 && text("Drag across the scene to move your plant.")}
        {n === 19 && text("Select all that apply.")}
        {list.length > 0 && (
          <View style={row}>
            {list.map((v) =>
              button(
                v.replaceAll("_", " "),
                () =>
                  change(key, [11, 19, 23].includes(n) ? toggle(a[key], v) : v),
                "chip",
                !!a[key]?.split("|").includes(v),
              ),
            )}
          </View>
        )}
        {n === 10 && a.light !== "Off" && (
          <Slider
            accessibilityLabel="Light intensity"
            minimumValue={0}
            maximumValue={100}
            value={Number(a.power)}
            onValueChange={(v) => change("power", String(v))}
            thumbTintColor={c.brass}
            minimumTrackTintColor={c.green}
          />
        )}
        {n === 13 && field("name", "Sanctuary name", 36)}
        {n === 14 &&
          button(
            "Return to customization",
            () => persist({ ...state, step: 5 }),
            "chip",
          )}
        {n === 15 && (
          <>
            <Catalogue
              token={token}
              dark={dark}
              choose={(b) =>
                draft((old) => ({
                  ...old,
                  title: b.title,
                  author: b.author,
                  isbn: b.isbn,
                  edition: b.key,
                }))
              }
            />
            {text(
              a.edition
                ? "Review edition " + a.edition
                : "Or enter a book manually. It joins your library when you finish setup.",
            )}
            {field("title", "Title", 500)}
            {field("author", "Author", 200)}
            {field("isbn", "ISBN (optional)", 20)}
          </>
        )}
        {n === 16 && text(a.title, "Italic", 24)}
        {n === 17 && (
          <>
            {text(week + " days out of seven", "Italic", 23)}
            <View style={row}>
              {Array.from({ length: 7 }, (_, i) =>
                button(
                  String(i + 1),
                  () => change("week", String(i + 1)),
                  "chip",
                  i < week,
                ),
              )}
            </View>
          </>
        )}
        {n === 18 && a.reminder === "On" && (
          <>
            {field("time", "Local time (HH:MM)", 5)}
            <View style={row}>
              {"Mon Tue Wed Thu Fri Sat Sun"
                .split(" ")
                .map((d) =>
                  button(
                    d,
                    () => change("days", toggle(a.days, d)),
                    "chip",
                    a.days?.includes(d),
                  ),
                )}
            </View>
            {text(
              Platform.OS === "web"
                ? "Web saves your preference. Scheduled alerts require the mobile app."
                : "You’ll be asked for notification access when you continue.",
            )}
          </>
        )}
        {n === 20 && (
          <>
            {text("Drag in any direction or tap a portrait.", "Italic", 19)}
            <Avatars
              value={a.avatar}
              set={(v) => change("avatar", v)}
              dark={dark}
              reduce={reduce}
            />
          </>
        )}
        {n === 21 && (
          <>
            <Portrait name={a.avatar} />
            {field("display", "Display name")}
            {field("username", "Username (optional)", 24)}
            {handle && text(handle)}
            {field("bio", "Short biography (optional)", 240)}
          </>
        )}
        {n === 22 &&
          text(
            "Referral codes aren’t available yet. You can continue without one.",
          )}
        {n === 23 &&
          text(
            "Where would you like to discover new stories? Choose any that interest you.",
          )}
      </>
    );
  }
  return (
    <GestureHandlerRootView style={{ flex: 1 }}>
      <SafeAreaView style={{ flex: 1, backgroundColor: c.bg }}>
        <KeyboardAvoidingView
          behavior={Platform.OS === "ios" ? "padding" : undefined}
          style={{ flex: 1 }}
        >
          <View
            style={{
              flex: 1,
              width: "100%",
              maxWidth: 570,
              alignSelf: "center",
              paddingHorizontal: 20,
            }}
          >
            {!splash && (
              <View
                style={{
                  ...row,
                  justifyContent: "space-between",
                  paddingVertical: 5,
                }}
              >
                {(setup && n > 1) || register || reset || page === "login"
                  ? button("‹ Back", back)
                  : text("BOOKLYNN", "Mono", 14)}
                {token ? button("Sign out", () => void run(clear)) : null}
                {button(dark ? "☼  Day" : "☾  Night", toggleTheme)}
              </View>
            )}
            {setup && (
              <>
                <View
                  style={{
                    height: 3,
                    backgroundColor: c.line,
                    marginBottom: 10,
                  }}
                >
                  <View
                    style={{
                      width: `${(n / 23) * 100}%` as const,
                      height: 3,
                      backgroundColor: c.brass,
                    }}
                  />
                </View>
                {text(
                  "CHAPTER  " + String(n).padStart(2, "0") + "  /  23",
                  "Mono",
                  12,
                )}
              </>
            )}
            <ScrollView
              pointerEvents={queued || busy ? "none" : "auto"}
              ref={scroll}
              keyboardShouldPersistTaps="handled"
              contentContainerStyle={{
                flexGrow: 1,
                justifyContent: "center",
                paddingVertical: 14,
              }}
            >
              <Animated.View
                key={page}
                entering={reduce ? undefined : FadeIn.duration(260)}
                style={{ gap: 14 }}
              >
                {splash ? (
                  <>
                    {scene}
                    <Animated.View
                      entering={
                        reduce ? undefined : FadeIn.delay(1250).duration(500)
                      }
                    >
                      {text("Booklynn", "Title", 46)}
                    </Animated.View>
                  </>
                ) : landing ? (
                  <>
                    {text("Booklynn", "Title", 52)}
                    {scene}
                    {text("Your personal reading sanctuary.", "Title", 32)}
                    {text(
                      "Read. Listen. Collect. Make every story yours.",
                      "Italic",
                      20,
                    )}
                    {button("Get Started", () => route("register"), "main")}
                    {button(
                      "I already have an account",
                      () => route("login"),
                      "chip",
                    )}
                  </>
                ) : setup ? (
                  <>
                    {text(
                      n === 1 ? "Welcome, " + a.display : steps[n],
                      "Title",
                      32,
                    )}
                    {content()}
                  </>
                ) : home ? (
                  <>
                    <Portrait name={a.avatar} />
                    {text("Welcome home, " + a.display, "Title", 32)}
                    {scene}
                    {text("MY LIBRARY  /  " + books.length, "Mono")}
                    {books.map((b) => (
                      <View key={b.id}>{text(b.title, "Italic", 21)}</View>
                    ))}
                    {button(
                      "Refresh library",
                      () => void run(() => load(token)),
                      "chip",
                    )}
                    {field(
                      "current",
                      "Current password for recovery code",
                      72,
                      true,
                    )}
                    {button(
                      "Generate new recovery code",
                      () =>
                        void run(async () => {
                          const r = await api<{ code: string }>(
                            "/auth/recovery-code",
                            token,
                            { password: f.current },
                          );
                          form({ code: r.code });
                        }),
                      "chip",
                    )}
                    {f.code && (
                      <Text selectable style={{ color: c.ink }}>
                        Save privately. This replaces your previous code.{" "}
                        {f.code}
                      </Text>
                    )}
                  </>
                ) : page === "retry" ? (
                  button(
                    "Retry loading your account",
                    () => void run(() => load(token)),
                    "main",
                  )
                ) : (
                  <>
                    {text(
                      register
                        ? "Begin your story."
                        : reset
                          ? "Recover your account."
                          : "Welcome back, reader.",
                      "Title",
                      36,
                    )}
                    {register && field("display", "Display name")}
                    {reset
                      ? field("code", "Saved recovery code", 43)
                      : field("email", "Email address", 255)}
                    {field(
                      "password",
                      reset ? "New password" : "Password",
                      72,
                      true,
                    )}
                    {(register || reset) && (
                      <>
                        {text("At least 8 characters, up to 72 bytes.")}
                        {field("confirm", "Confirm password", 72, true)}
                      </>
                    )}
                    {button(visible ? "Hide passwords" : "Show passwords", () =>
                      show(!visible),
                    )}
                    {register &&
                      button(
                        (f.terms ? "☑" : "☐") +
                          "  I accept the Terms and Privacy Policy",
                        () => form({ ...f, terms: f.terms ? "" : "yes" }),
                        "chip",
                      )}
                    {button(
                      register
                        ? "Create Account"
                        : reset
                          ? "Reset Password"
                          : "Sign In",
                      submit,
                      "main",
                    )}
                    {page === "login" &&
                      button("Forgot password?", () => route("recover"))}
                    {button(
                      page === "login" ? "Create an account" : "Sign In",
                      () => route(page === "login" ? "register" : "login"),
                    )}
                  </>
                )}
              </Animated.View>
            </ScrollView>
            {busy && text("Please wait…", "Italic", 18)}
            {!!error && (
              <View accessibilityRole="alert">
                {text(error)}
                {setup &&
                  button(
                    "Reload saved progress",
                    () => void run(() => load(token)),
                  )}
              </View>
            )}
            {setup && queued
              ? button("Retry save", () => persist(queued), "main")
              : setup && (
                  <View style={{ paddingVertical: 9, gap: 4 }}>
                    {button(
                      n === 1
                        ? "Begin"
                        : n === 23
                          ? "Enter My Sanctuary"
                          : "Continue",
                      () => forward(),
                      "main",
                    )}
                    {[3, 7, 11, 12, 15, 17, 18, 19, 22, 23].includes(n) &&
                      button("Skip", () => forward(true))}
                  </View>
                )}
          </View>
        </KeyboardAvoidingView>
      </SafeAreaView>
    </GestureHandlerRootView>
  );
}
