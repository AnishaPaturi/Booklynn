import React, { useCallback, useEffect, useRef, useState } from "react";
import {
  ActivityIndicator,
  AppState,
  BackHandler,
  FlatList,
  KeyboardAvoidingView,
  PanResponder,
  Platform,
  Pressable,
  ScrollView,
  Share,
  Text,
  TextInput,
  useWindowDimensions,
  View,
} from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { GestureHandlerRootView } from "react-native-gesture-handler";
import Animated, { FadeIn, useReducedMotion } from "react-native-reanimated";
import { randomUUID } from "expo-crypto";
import { CameraView, useCameraPermissions } from "expo-camera";
import * as Picker from "expo-document-picker";
import Papa from "papaparse";
import { Artwork, metadata, multipart } from "./Artwork";
import { File } from "expo-file-system";
import { api } from "../api";
import { Answers, palette, toggle } from "../model";
import { Portrait } from "../Avatars";
import { Studio, homeScene } from "./Studio";
import { ordered, type ShelfScene } from "./rig";
import { Room } from "../Room";
import { binding, Jacket, Volume } from "./Volume";
import {
  Book,
  Data,
  Draft,
  Status,
  blank,
  clean,
  dateKey,
  duplicate,
  duration,
  edit,
  fields,
  isbn,
  payload,
  progress,
  select,
  sorts,
  statuses,
  streak,
  unpack,
  validIsbn,
} from "./model";
import Reader, { audioFile, Attachment } from "./Reader";
import { DEFAULT_READER_PREFERENCES } from "../phased/defaults";
import { flushSyncQueue } from "../phased/offline";
import { ReadingHub } from "../phased/ReadingHub";
import { EbookImportModal } from "../phased/EbookImportModal";
import { HybridReader } from "../phased/HybridReader";
import { CustomizeReader } from "../phased/CustomizeReader";
import { JournalApp } from "../phased/JournalApp";
import { ReadingSessionsScreen } from "../phased/ReadingSessionsScreen";
import { IllustratedReviewStudio } from "../phased/IllustratedReviewStudio";
import { ReviewCollection } from "../phased/ReviewCollection";
import { CompletionModal } from "../phased/CompletionModal";
import type {
  IllustratedReviewRecord,
  PhaseENarrationBridge,
  ReaderMode,
  ReaderPreferences,
  ReadingLocationAnchor,
} from "../phased/types";

type Page =
  | "Home"
  | "ReadingHub"
  | "Library"
  | "Journal"
  | "Discover"
  | "Shelves"
  | "Profile"
  | "Search"
  | "Favourites"
  | "Details"
  | "Add"
  | "Edit"
  | "Remove"
  | "Trash"
  | "Browse"
  | "Activity"
  | "Alerts"
  | "Scan"
  | "Files"
  | "Import"
  | "Discard"
  | "Review"
  | "Preview"
  | "History"
  | "Transition"
  | "Erase"
  | "Remove review"
  | "Read"
  | "HybridReader"
  | "CustomizeReader"
  | "Sessions"
  | "ReviewCollection"
  | "ReviewStudio";
type Edition = {
  title: string;
  author: string;
  key: string;
  isbn: string;
  cover: number;
};
type EventRow = {
  id: string;
  newStatus: Status;
  currentPage: number;
  changedAt: string;
};
type Props = {
  a: Answers;
  userId: string;
  token: string;
  dark: boolean;
  theme: () => void;
  logout: () => Promise<void>;
  recovery: React.ReactNode;
};
const tabs: Page[] = [
  "Home",
  "ReadingHub",
  "Library",
  "Journal",
  "Shelves",
  "Discover",
  "Profile",
];
const tabLabels: Partial<Record<Page, string>> = {
  ReadingHub: "Read",
  Journal: "Journal",
};
const labels: Partial<Record<Page, string>> = {
  Edit: "Catalogue entry",
  Details: "Book details",
  Remove: "Remove from library?",
  Alerts: "Notifications",
  Add: "Add a book",
  Scan: "Scan an ISBN",
  Import: "Import collection",
  Review: "Rating & review",
  History: "Reading history",
  Preview: "Check your edition",
  ReadingHub: "Reading Hub",
  CustomizeReader: "Reader & Environment",
  Journal: "Personal Journal",
  Sessions: "Reading Sessions",
  ReviewCollection: "Illustrated Reviews",
  ReviewStudio: "Illustrated Review Studio",
};
const formats = ["Physical", "Ebook", "Audiobook"];
const choices = Object.keys(statuses).slice(0, 4) as Status[];
const row = {
  flexDirection: "row",
  flexWrap: "wrap",
  alignItems: "center",
  gap: 8,
} as const;
const empty: Data = {
  books: [],
  deleted: [],
  shelves: [],
  hidden: [],
  activity: [],
  alerts: [],
};
type Layout = { widget_x: number; widget_y: number; view_mode: string };
type Snapshot = Parameters<typeof unpack>[0] & { layout: Layout[] };
const startLayout = { widget_x: 50, widget_y: 50, view_mode: "List" };
const names: Record<string, string> = {
  isbn: "ISBN",
  author: "Author",
  title: "Title",
  publicationDate: "Publication date",
  startedAt: "Start date",
  completedAt: "Completion date",
  totalPages: "Page count",
  currentPage: "Current page",
  seriesNumber: "Series number",
  seconds: "Listening position (seconds)",
  audioDurationSeconds: "Duration (seconds)",
  reason: "DNF reason",
  location: "Reading location",
  tags: "Personal tags",
};
const fieldName = (k: string) =>
  names[k] || k.charAt(0).toUpperCase() + k.slice(1);
const message = (e: unknown) =>
  e instanceof Error ? e.message : "Unable to complete this action.";
const limit = (v: number) => Math.max(0, Math.min(100, Math.round(v)));
function ActivityCard({
  layout,
  save,
  children,
  open,
  background,
}: {
  layout: Layout;
  save: (v: Layout) => void;
  children: React.ReactNode;
  open: () => void;
  background: string;
}) {
  const [drag, move] = useState(false),
    [pos, place] = useState(layout);
  const [width, measure] = useState(320);
  useEffect(() => place(layout), [layout]);
  const pan = PanResponder.create({
    onStartShouldSetPanResponder: () => drag,
    onMoveShouldSetPanResponder: () => drag,
    onPanResponderMove: (_, g) =>
      place({
        ...layout,
        widget_x: limit(layout.widget_x + (g.dx * 100) / (width * 0.16)),
        widget_y: limit(layout.widget_y + (g.dy * 100) / 46),
      }),
    onPanResponderRelease: (_, g) => {
      move(false);
      save({
        ...layout,
        widget_x: limit(layout.widget_x + (g.dx * 100) / (width * 0.16)),
        widget_y: limit(layout.widget_y + (g.dy * 100) / 46),
      });
    },
    onPanResponderTerminate: () => {
      place(layout);
      move(false);
    },
  });
  return (
    <View
      onLayout={(e) => measure(e.nativeEvent.layout.width)}
      style={{ height: 158 }}
    >
      <View
        {...pan.panHandlers}
        style={{
          position: "absolute",
          left: (width * 0.16 * pos.widget_x) / 100,
          width: "84%",
          top: (46 * pos.widget_y) / 100,
          backgroundColor: background,
          borderRadius: 10,
          padding: 13,
          elevation: drag ? 7 : 1,
          transform: [{ scale: drag ? 1.04 : 1 }],
        }}
      >
        <Pressable disabled={drag} onPress={open} accessibilityRole="button">
          {children}
        </Pressable>
      </View>
      <Pressable
        accessibilityRole="button"
        onPress={() => move(!drag)}
        style={{ position: "absolute", bottom: 0, right: 0, padding: 8 }}
      >
        <Text
          style={{
            backgroundColor: "#6B2D25",
            color: "#fff",
            padding: 5,
            borderRadius: 5,
          }}
        >
          {drag ? "Drag or cancel" : "Move"}
        </Text>
      </Pressable>
    </View>
  );
}
export default function LibraryApp({
  a,
  userId,
  token,
  dark,
  theme,
  logout,
  recovery,
}: Props) {
  const { width } = useWindowDimensions(),
    wide = width >= 860,
    reduce = useReducedMotion(),
    c = palette(dark);
  const [approved, showApproved] = useState<ShelfScene>();
  const [studio, setStudio] = useState("home");
  const [trail, stack] = useState<Page[]>(["Home"]),
    page = trail[trail.length - 1];
  const [prefs, setPrefs] = useState<ReaderPreferences>(
    DEFAULT_READER_PREFERENCES,
  );
  const [bookPrefsMap, setBookPrefsMap] = useState<
    Record<string, ReaderPreferences>
  >({});
  const [readerMode, setReaderMode] = useState<ReaderMode>(
    DEFAULT_READER_PREFERENCES.preferredMode,
  );
  const [readerAnchor, setReaderAnchor] = useState<ReadingLocationAnchor>();
  const [journalBook, setJournalBook] = useState<Book>();
  const [sessionsBook, setSessionsBook] = useState<Book>();
  const [reviewBook, setReviewBook] = useState<Book>();
  const [editingReview, setEditingReview] =
    useState<IllustratedReviewRecord>();
  const [importModalOpen, setImportModalOpen] = useState(false);
  const [importTargetBook, setImportTargetBook] = useState<Book>();
  const [completionBook, setCompletionBook] = useState<Book>();
  const [completionPage, setCompletionPage] = useState<number>();
  const [completionTotal, setCompletionTotal] = useState<number>();
  const [aiConsentGranted, setAiConsentGranted] = useState(false);
  const phaseEBridgeRef = useRef<PhaseENarrationBridge | null>(null);
  useEffect(() => {
    if (!["Home", "HybridReader", "CustomizeReader"].includes(page)) return;
    let active = true;
    const pull = () =>
      homeScene(token)
        .then((s) => {
          if (active) showApproved(s);
        })
        .catch(() => {});
    void pull();
    const timer = setInterval(pull, 60000);
    return () => {
      active = false;
      clearInterval(timer);
    };
  }, [page, token]);
  const [data, put] = useState<Data>(empty),
    [layout, position] = useState(startLayout);
  const [busy, wait] = useState(false),
    [ready, loaded] = useState(false),
    [error, fail] = useState(""),
    [notice, notify] = useState("");
  const [query, type] = useState(""),
    [filter, narrow] = useState("All"),
    [sort, order] = useState(sorts[0]),
    [scope, source] = useState("All"),
    [showFilters, filters] = useState(false);
  const [shelf, chooseShelf] = useState(""),
    [shelfName, rename] = useState(""),
    [selected, mark] = useState<string[]>([]),
    [id, choose] = useState("");
  const [draft, write] = useState<Draft>(blank),
    [original, remember] = useState(""),
    [version, revision] = useState(0),
    [intent, operation] = useState(""),
    [separate, another] = useState(false);
  const [pending, remove] = useState<Book[]>([]),
    [undo, recover] = useState<string[]>([]),
    [stars, rate] = useState(0),
    [review, comment] = useState("");
  const [editions, results] = useState<Edition[]>([]),
    [lookup, searchState] = useState(""),
    [topic, browse] = useState(""),
    [tick, refresh] = useState(0);
  const [cycles, archive] = useState<
    {
      id: string;
      started_at: string;
      completed_at: string;
      previous_status: Status;
      page_number: number;
      review: string;
      stars: number;
    }[]
  >([]);
  const [transition, target] = useState<Status>("TO_READ"),
    [erase, askErase] = useState<{ path: string; name: string }>(),
    [confirmation, confirmName] = useState("");
  const [activeFile, play] = useState<Attachment>();
  useEffect(() => {
    let active = true;
    api<{
      globalPreferences: ReaderPreferences;
      bookOverrides: Record<string, ReaderPreferences>;
    }>("/reader-preferences", token)
      .then((res) => {
        if (!active) return;
        if (res.globalPreferences) {
          setPrefs({
            ...DEFAULT_READER_PREFERENCES,
            ...res.globalPreferences,
          });
        }
        if (res.bookOverrides) setBookPrefsMap(res.bookOverrides);
      })
      .catch(() => {});
    return () => {
      active = false;
    };
  }, [token]);
  useEffect(() => {
    const syncOffline = () => {
      void flushSyncQueue(userId, token);
    };
    syncOffline();
    const sub = AppState.addEventListener("change", (s) => {
      if (s === "active") syncOffline();
    });
    if (Platform.OS === "web" && typeof window !== "undefined") {
      window.addEventListener("online", syncOffline);
      return () => {
        sub.remove();
        window.removeEventListener("online", syncOffline);
      };
    }
    return () => sub.remove();
  }, [userId, token]);
  async function saveGlobalPrefs(next: ReaderPreferences) {
    setPrefs(next);
    await api("/reader-preferences", token, next, undefined, false, "PUT");
  }
  async function saveBookPrefs(bookId: string, next: ReaderPreferences) {
    setBookPrefsMap((old) => ({ ...old, [bookId]: next }));
    await api(
      `/reader-preferences/books/${bookId}`,
      token,
      next,
      undefined,
      false,
      "PUT",
    );
  }
  async function clearBookPrefs(bookId: string) {
    setBookPrefsMap((old) => {
      const next = { ...old };
      delete next[bookId];
      return next;
    });
    await api(
      `/reader-preferences/books/${bookId}`,
      token,
      undefined,
      undefined,
      false,
      "DELETE",
    );
  }
  function openHybridFile(
    b: Book,
    f: Attachment,
    mode?: ReaderMode,
    anchor?: ReadingLocationAnchor,
  ) {
    choose(b.id);
    play(f);
    const effective = bookPrefsMap[b.id] || prefs;
    setReaderMode(mode || effective.preferredMode || "conventional");
    setReaderAnchor(anchor);
    go("HybridReader");
  }
  function readFile(f: Attachment) {
    play(f);
    if (!audioFile(f) && current) {
      const effective = bookPrefsMap[current.id] || prefs;
      setReaderMode(effective.preferredMode || "conventional");
      setReaderAnchor(undefined);
      go("HybridReader");
      return;
    }
    go("Read");
  }
  function resume(
    b: Book,
    audio: boolean,
    mode?: ReaderMode,
    anchor?: ReadingLocationAnchor,
  ) {
    void run(async () => {
      const items = await api<Attachment[]>("/books/" + b.id + "/files", token);
      choose(b.id);
      attach(items);
      const matching = items.filter((f) => audioFile(f) === audio);
      if (!audio && matching.length >= 1) {
        const picked =
          (anchor?.bookFileId &&
            matching.find((m) => m.id === anchor.bookFileId)) ||
          matching[0];
        openHybridFile(b, picked, mode, anchor);
      } else if (matching.length === 1) {
        readFile(matching[0]);
      } else {
        go("Files");
        if (!matching.length) notify("Attach the matching file to continue.");
      }
    });
  }
  function resumeButtons(b: Book) {
    return (
      <View style={row}>
        {b.details.formats.includes("Ebook") &&
          btn("Continue reading", () => resume(b, false))}
        {b.details.formats.includes("Audiobook") &&
          btn("Continue listening", () => resume(b, true))}
      </View>
    );
  }
  const [files, attach] = useState<Attachment[]>([]),
    [events, history] = useState<EventRow[]>([]),
    [permission, ask] = useCameraPermissions();
  const [csv, rows] = useState<string[][]>([]),
    [mapping, map] = useState<Record<string, string>>({}),
    [summary, report] = useState(""),
    [upload, pick] = useState<Picker.DocumentPickerAsset[]>();
  const lock = useRef(false),
    alive = useRef(true),
    generation = useRef(0),
    scanned = useRef(false),
    scroll = useRef<ScrollView>(null);
  const current = data.books.find((b) => b.id === id),
    view = layout.view_mode;
  const reload = useCallback(async () => {
    const seq = ++generation.current;
    const snap = await api<Snapshot>("/library", token);
    if (!alive.current || generation.current !== seq) return;
    put(unpack(snap));
    position(snap.layout[0] || startLayout);
    loaded(true);
  }, [token]);
  const problem = useCallback(
    (e: unknown) => {
      if (alive.current) {
        fail(message(e));
        if (message(e).startsWith("Session expired")) void logout();
      }
    },
    [logout],
  );
  useEffect(() => {
    alive.current = true;
    const sync = () => {
      if (!lock.current) void reload().catch(problem);
    };
    sync();
    const sub = AppState.addEventListener("change", (s) => {
      if (s === "active") sync();
    });
    const interval = setInterval(() => {
      if (
        AppState.currentState === "active" &&
        ["Home", "Library", "Shelves", "Favourites", "Details"].includes(page)
      )
        sync();
    }, 60000);
    return () => {
      alive.current = false;
      sub.remove();
      clearInterval(interval);
    };
  }, [reload, problem, page]);
  async function run(task: () => Promise<void>) {
    if (lock.current) return;
    lock.current = true;
    wait(true);
    notify("");
    fail("");
    try {
      await task();
    } catch (e) {
      problem(e);
    } finally {
      lock.current = false;
      wait(false);
    }
  }
  function go(p: Page, root = false) {
    fail("");
    notify("");
    mark([]);
    filters(false);
    if (p === "Search" || p === "Library" || p === "Favourites") {
      type("");
      source("All");
      narrow("All");
      chooseShelf("");
    }
    stack((old) => (root ? [p] : [...old, p]));
  }
  function pop(count = 1) {
    stack((old) => (old.length > count ? old.slice(0, -count) : ["Home"]));
    fail("");
    notify("");
    mark([]);
  }
  function back() {
    if (busy) return;
    if (
      page === "Review" &&
      (stars !== (current?.stars || 0) || review !== (current?.review || ""))
    ) {
      go("Discard");
      return;
    }
    if (selected.length) {
      mark([]);
      return;
    }
    if (page === "Edit" && JSON.stringify(draft) !== original) {
      go("Discard");
      return;
    }
    if (trail.length === 1) go("Home", true);
    else pop();
  }
  useEffect(() => {
    const sub = BackHandler.addEventListener("hardwareBackPress", () => {
      if (page === "Home" && !busy) return false;
      back();
      return true;
    });
    return () => sub.remove();
  });
  useEffect(() => {
    scroll.current?.scrollTo({ y: 0, animated: false });
    scanned.current = false;
  }, [page]);
  const discovery = page === "Browse" || page === "Discover";
  const seed =
    topic ||
    data.books.find((b) => b.favorite && b.author !== "Unknown Author")
      ?.author ||
    data.books.find((b) => b.details.genre)?.details.genre ||
    (a.motivation?.includes("Learning") ? "history" : "literature");
  const phrase = discovery
    ? seed
    : page === "Search" && scope !== "My Library"
      ? query.trim()
      : "";
  useEffect(() => {
    results([]);
    searchState("");
    if (phrase.length < 3) return;
    const abort = new AbortController();
    searchState("Searching the catalogue…");
    const timer = setTimeout(
      () =>
        api<Edition[]>(
          "/catalogue?q=" + encodeURIComponent(phrase),
          token,
          undefined,
          abort.signal,
        )
          .then((list) => {
            if (!abort.signal.aborted) {
              results(list);
              searchState(list.length ? "" : "No editions found.");
            }
          })
          .catch((e) => {
            if (!abort.signal.aborted) searchState(message(e));
          }),
      1100,
    );
    return () => {
      abort.abort();
      clearTimeout(timer);
    };
  }, [phrase, tick, token]);
  function open(book: Book) {
    choose(book.id);
    go("Details");
  }
  function editor(d = blank(), b?: Book, file?: Picker.DocumentPickerAsset[]) {
    write(d);
    remember(JSON.stringify(d));
    choose(b?.id || "");
    revision(b?.revision || 0);
    operation(randomUUID());
    another(false);
    pick(file);
    go("Edit");
  }
  const update = (key: string, value: string) => {
    operation(randomUUID());
    write((old) => ({ ...old, [key]: value }));
    another(false);
  };
  const mutate = (b: Book | undefined, action: string, other: object = {}) =>
    api<{ id: string }>("/library", token, {
      operation: randomUUID(),
      revision: b?.revision || 0,
      id: b?.id,
      action,
      favorite: false,
      separateEdition: false,
      ...other,
    });
  function action(b: Book, kind: string, values: object = {}, done = "Saved") {
    void run(async () => {
      await mutate(b, kind, values);
      await reload();
      notify(done);
    });
  }
  function favorite(b: Book) {
    action(
      b,
      "favorite",
      { favorite: !b.favorite },
      b.favorite ? "Removed from favourites" : "Added to favourites",
    );
  }
  function confirm(books: Book[]) {
    remove(books);
    go("Remove");
  }
  function arrange(v: Layout) {
    void run(async () => {
      await api("/library/layout", token, {
        x: v.widget_x,
        y: v.widget_y,
        mode: v.view_mode,
      });
      position(v);
    });
  }
  function batch(list: Book[], kind: string, values: object = {}) {
    void run(async () => {
      const changed: string[] = [];
      try {
        for (const b of list) {
          await mutate(b, kind, values);
          changed.push(b.id);
        }
      } finally {
        if (kind === "trash") recover(changed);
        if (kind === "restore") recover([]);
        await reload();
        mark([]);
        notify(changed.length + " of " + list.length + " saved");
      }
      if (kind === "trash") {
        stack(["Library"]);
        type("");
        chooseShelf("");
        narrow("All");
      }
    });
  }
  function viewShelf(s: string) {
    go("Library");
    chooseShelf(s);
  }
  function inspect(b: Book, p: Page) {
    if (p === "Edit") {
      editor(edit(b), b);
      return;
    }
    if (p === "Review") {
      rate(b.stars || 0);
      comment(b.review || "");
      revision(b.revision);
    }
    if (p === "Files" || p === "History")
      void run(async () => {
        if (p === "Files")
          attach(await api("/books/" + b.id + "/files", token));
        else {
          const [entries, runs] = await Promise.all([
            api<EventRow[]>("/books/" + b.id + "/history", token),
            api<typeof cycles>("/library/" + b.id + "/cycles", token),
          ]);
          history(entries);
          archive(runs);
        }
        go(p);
      });
    else go(p);
  }
  async function selectFile(kind: string) {
    const res = await Picker.getDocumentAsync({
      type: kind === "cover" ? "image/*" : "*/*",
      copyToCacheDirectory: true,
      multiple: kind === "Audiobook",
    });
    if (res.canceled) return;
    const sortedFiles = [...res.assets].sort((a, b) =>
      a.name.localeCompare(b.name, undefined, { numeric: true }),
    );
    const file = sortedFiles[0];
    const ext = file.name.split(".").pop()?.toLowerCase() || "";
    const allowed =
      kind === "cover"
        ? ["jpg", "jpeg", "png", "webp"]
        : kind === "CSV"
          ? ["csv"]
          : kind === "Audiobook"
            ? ["mp3", "m4a", "m4b"]
            : kind === "Ebook"
              ? ["epub", "pdf", "txt"]
              : ["epub", "pdf", "txt", "mp3", "m4a", "m4b"];
    if (
      !allowed.includes(ext) ||
      sortedFiles.some(
        (f) => !allowed.includes(f.name.split(".").pop()?.toLowerCase() || ""),
      )
    )
      throw Error("Choose a " + allowed.join(", ") + " file.");
    if (kind === "CSV") {
      if ((file.size || 0) > 3000000)
        throw Error("Choose a CSV smaller than 3 MB.");
      const raw = file.file
        ? await file.file.text()
        : await new File(file.uri).text();
      const parsed = Papa.parse<string[]>(raw, { skipEmptyLines: "greedy" });
      if (parsed.errors.length || parsed.data.length < 2)
        throw Error("Check the CSV headers, quotes and data rows.");
      const [headers, ...body] = parsed.data;
      if (
        body.some((v) => v.length !== headers.length) ||
        new Set(headers).size !== headers.length
      )
        throw Error(
          "Each row needs the same number of fields and unique headers.",
        );
      rows(parsed.data);
      map(
        Object.fromEntries(
          headers.map((h) => [
            h,
            fields.find(
              (k) => clean(k) === clean(h) || clean(fieldName(k)) === clean(h),
            ) || "",
          ]),
        ),
      );
      report("");
      go("Import");
      return;
    }
    if (page === "Files" && current) {
      if (kind !== "cover") await metadata(file, token);
      await sendFile(current.id, file, kind === "cover");
      attach(await api("/books/" + current.id + "/files", token));
      await reload();
      notify("Upload saved");
      return;
    }
    const info = await metadata(file, token);
    if (sortedFiles.length > 1) {
      let total = Number(info.audioDurationSeconds || 0),
        known = !!total;
      for (const next of sortedFiles.slice(1)) {
        const track = await metadata(next, token);
        if (!track.audioDurationSeconds) known = false;
        total += Number(track.audioDurationSeconds || 0);
      }
      info.audioDurationSeconds = known ? String(total) : "";
    }
    editor(
      {
        ...blank(),
        title: file.name.replace(/\.[^.]+$/, ""),
        formats: kind,
        ...info,
      },
      undefined,
      sortedFiles,
    );
  }
  async function sendFile(
    bookId: string,
    file: Picker.DocumentPickerAsset,
    cover = false,
  ) {
    const form = multipart(file);
    await api("/books/" + bookId + (cover ? "/cover" : "/files"), token, form);
  }
  function save() {
    void run(async () => {
      const body = payload(draft);
      const added = await mutate(current, "save", {
        ...body,
        id: id || undefined,
        revision: version,
        operation: intent,
        separateEdition: separate,
      });
      let failed = "";
      if (upload)
        try {
          for (const file of upload) await sendFile(added.id, file);
        } catch (e) {
          failed = "Book saved. Retry the file in Manage files. " + message(e);
        }
      await reload();
      pick(undefined);
      choose(added.id);
      stack(["Library", "Details"]);
      chooseShelf("");
      narrow("All");
      type("");
      if (failed) fail(failed);
      else notify(id ? "Changes saved" : "Added to library");
    });
  }
  function adopt(b: Edition) {
    editor({
      ...blank(),
      title: b.title,
      author: b.author,
      isbn: b.isbn || "",
      edition: b.key,
      cover: b.cover ? String(b.cover) : "",
    });
  }
  const section = {
    backgroundColor: c.paper,
    padding: 16,
    gap: 10,
    borderRadius: 10,
    borderWidth: 1,
    borderColor: c.line,
  };
  const title = (s: string, size = 26) => (
    <Text
      style={{
        fontFamily: "Title",
        fontSize: size,
        color: c.ink,
        lineHeight: size * 1.16,
      }}
    >
      {s}
    </Text>
  );
  const text = (s: string, meta = false) => (
    <Text
      style={{
        fontFamily: meta ? "Mono" : "Body",
        fontSize: meta ? 12 : 15,
        lineHeight: meta ? 18 : 22,
        color: meta ? c.meta : c.body,
      }}
    >
      {s}
    </Text>
  );
  function btn(label: string, fn: () => void, active = false, key = label) {
    return (
      <Pressable
        accessibilityRole="button"
        accessibilityState={{ selected: active, disabled: busy }}
        key={key}
        disabled={busy}
        onPress={fn}
        style={({ pressed }) => ({
          minHeight: 43,
          justifyContent: "center",
          paddingVertical: 9,
          paddingHorizontal: 13,
          borderRadius: 8,
          backgroundColor: active ? c.accent : pressed ? c.well : c.paper,
          borderWidth: 1,
          borderColor: active ? c.accent : c.line,
          opacity: busy ? 0.62 : 1,
          transform: [{ scale: pressed && !reduce ? 0.96 : 1 }],
        })}
      >
        <Text
          style={{
            fontFamily: "Body",
            fontSize: 14,
            textAlign: "center",
            color: active ? "#fff8ed" : c.body,
          }}
        >
          {label}
        </Text>
      </Pressable>
    );
  }
  function input(
    label: string,
    value: string,
    set: (v: string) => void,
    max = 100,
    multi = false,
  ) {
    return (
      <View key={label} style={{ gap: 5 }}>
        {text(label, true)}
        <TextInput
          accessibilityLabel={label}
          autoCapitalize="none"
          value={value || ""}
          editable={!busy}
          onChangeText={set}
          maxLength={max}
          multiline={multi}
          style={{
            color: c.ink,
            fontFamily: "Body",
            fontSize: 16,
            padding: 12,
            minHeight: multi ? 96 : 46,
            borderWidth: 1,
            borderColor: c.line,
            backgroundColor: c.paper,
            borderRadius: 7,
          }}
        />
      </View>
    );
  }
  function status(s: string) {
    return statuses[s as Status] || s;
  }
  function shelfButtons(list: Book[]) {
    return data.shelves.map((s) => {
      const on = list.every((b) => s.bookIds.includes(b.id));
      return btn(
        (on ? "Remove from " : "Add to ") + s.name,
        () =>
          batch(
            list.filter((b) => on || !s.bookIds.includes(b.id)),
            on ? "unshelf" : "shelf",
            { shelf: s.id },
          ),
        on,
        s.id,
      );
    });
  }
  function meta(b: Book) {
    return [
      b.details.formats.split("|").join(" · "),
      status(b.readingStatus),
      b.totalPages ? progress(b) + "%" : "",
      b.favorite ? "♥ Favourite" : "",
    ]
      .filter(Boolean)
      .join("  ·  ");
  }
  function card(b: Book) {
    const selectedHere = selected.includes(b.id);
    function toggleBook() {
      mark((old) =>
        old.includes(b.id) ? old.filter((v) => v !== b.id) : [...old, b.id],
      );
    }
    return (
      <View
        key={b.id}
        style={{
          ...row,
          backgroundColor: selectedHere ? c.well : c.paper,
          padding: 10,
          borderRadius: 9,
          borderWidth: 1,
          borderColor: selectedHere ? c.brass : c.line,
        }}
      >
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={b.title}
          style={{
            flex: 1,
            flexDirection: "row",
            alignItems: "center",
            gap: 13,
          }}
          onLongPress={toggleBook}
          onPress={() => (selected.length ? toggleBook() : open(b))}
        >
          <Jacket book={b} token={token} width={54} />
          <View style={{ flex: 1, gap: 3 }}>
            {title(b.title, 20)}
            {text(b.author)}
            {text(meta(b), true)}
          </View>
        </Pressable>
        {btn(
          selected.length ? (selectedHere ? "✓" : "+") : b.favorite ? "♥" : "♡",
          () => (selected.length ? toggleBook() : favorite(b)),
          selectedHere || b.favorite,
        )}
      </View>
    );
  }
  const sorted = select(data.books, "", "All", sorts[0]);
  const group = data.shelves.find((s) => s.id === shelf);
  const members = group ? new Set(group.bookIds) : null;
  const entries = select(
    data.books.filter(
      (b) =>
        (page !== "Favourites" || b.favorite) &&
        (!members || members.has(b.id)),
    ),
    query,
    filter,
    sort,
  );
  const marked = data.books.filter((b) => selected.includes(b.id));
  const today = data.activity.find((d) => d.day === dateKey()),
    year = dateKey().slice(0, 4);
  const count = data.books.filter(
    (b) => b.readingStatus === "COMPLETED" && b.completedAt?.startsWith(year),
  ).length;
  const cards = (label: string, books: Book[], all?: () => void) => (
    <View style={{ gap: 9 }}>
      <View style={{ ...row, justifyContent: "space-between" }}>
        {title(label, 24)}
        {all && btn("View all", all)}
      </View>
      {books.slice(0, 4).map(card)}
    </View>
  );
  const searchBar = input(
    "Title, author, ISBN, genre, series or tag",
    query,
    type,
  );
  const volumes = (list: Book[]) =>
    list.slice(0, 19).map((b) => ({ id: b.id, color: binding(b.id) }));
  const room = (books: Book[]) => (
    <Room
      a={page === "Home" && approved ? { ...a, wood: approved.wood } : a}
      figure={
        page === "Home" && approved?.visible ? approved.figure : undefined
      }
      dark={dark}
      reduce={reduce}
      volumes={volumes(
        page === "Home" && approved ? ordered(books, approved.order) : books,
      )}
      openBook={(key) => {
        const b = books.find((v) => v.id === key);
        if (b) open(b);
      }}
    />
  );
  function location(b: Book) {
    return (
      <View style={{ gap: 4 }}>
        {text(meta(b), true)}
        {(!!b.currentPage || !!b.totalPages) &&
          text(
            "Page " +
              (b.currentPage || 0) +
              (b.totalPages ? " of " + b.totalPages : ""),
          )}
        {!!b.details.chapter && text("Chapter " + b.details.chapter)}
        {!!b.details.location && text(b.details.location)}
        {!!b.audioDurationSeconds &&
          text(
            duration(+b.details.seconds! || 0) +
              " · " +
              duration(
                Math.max(
                  0,
                  b.audioDurationSeconds - (+b.details.seconds! || 0),
                ),
              ) +
              " left",
          )}
        <View style={{ height: 5, borderRadius: 4, backgroundColor: c.line }}>
          <View
            style={{
              width: `${progress(b)}%`,
              backgroundColor: c.green,
              height: 5,
            }}
          />
        </View>
      </View>
    );
  }
  function home() {
    const active = sorted.filter(
      (b) => b.readingStatus === "CURRENTLY_READING",
    );
    const done = sorted
      .filter((b) => b.readingStatus === "COMPLETED")
      .sort((a, b) => (b.completedAt || "").localeCompare(a.completedAt || ""));
    const favs = sorted.filter((b) => b.favorite),
      tbr = sorted.filter((b) => b.readingStatus === "TO_READ");
    return (
      <>
        <View style={{ ...row, flexWrap: "nowrap" }}>
          <View style={{ flex: 1 }}>
            {text("YOUR READING ROOM  /  " + year, true)}
            {title("Welcome home, " + a.display, 32)}
          </View>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="Profile portrait"
            onPress={() => go("Profile", true)}
          >
            <Portrait name={a.avatar} />
          </Pressable>
        </View>
        {room(sorted)}
        <View style={{ ...row, justifyContent: "space-between" }}>
          {text(
            data.books.length +
              (data.books.length === 1 ? " book  ·  " : " books  ·  ") +
              streak(data.activity) +
              " day streak",
            true,
          )}
          <View style={row}>
            {btn("Reading Hub", () => go("ReadingHub", true))}
            {btn("Sessions", () => {
              setSessionsBook(undefined);
              go("Sessions");
            })}
            {btn("Add a book", () => go("Add"), true)}
          </View>
        </View>
        {active.length > 0 && (
          <>
            <View style={{ ...row, justifyContent: "space-between" }}>
              {title("In progress")}
              {btn("View all", () => {
                go("Library");
                narrow("CURRENTLY_READING");
              })}
            </View>
            <ScrollView horizontal contentContainerStyle={{ gap: 12 }}>
              {active.slice(0, 12).map((b) => (
                <Pressable
                  key={b.id}
                  onPress={() => open(b)}
                  style={{ ...section, width: Math.min(width - 65, 342) }}
                >
                  <View style={{ ...row, flexWrap: "nowrap" }}>
                    <Jacket book={b} token={token} />
                    <View style={{ flex: 1 }}>
                      {title(b.title, 22)}
                      {text(b.author)}
                      {location(b)}
                    </View>
                  </View>
                  {resumeButtons(b)}
                  {btn("Update progress", () => editor(edit(b), b))}
                </Pressable>
              ))}
            </ScrollView>
          </>
        )}
        {!sorted.length && (
          <View style={section}>
            {title("A shelf waiting for its first story")}
            {text(
              "Find an edition, import a file or catalogue the book beside you.",
            )}
            {btn("Find a book", () => go("Search"))}
          </View>
        )}
        {!!sorted.length &&
          cards("Recently added", sorted, () => go("Library", true))}
        <ActivityCard
          background={c.well}
          layout={layout}
          save={arrange}
          open={() => go("Activity")}
        >
          {text("TODAY  ·  ACTIVITY", true)}
          {title(
            (today?.pages_read || 0) +
              " pages · " +
              Math.floor((today?.listening_seconds || 0) / 60) +
              " min",
            21,
          )}
          {text((today?.chapters_listened || 0) + " chapters heard")}
        </ActivityCard>
        <View style={section}>
          {title("Your reading year")}
          {text(
            count +
              " completed" +
              (a.goal && (!a.year || a.year === year)
                ? " of " +
                  a.goal +
                  "  ·  " +
                  Math.floor((count / Number(a.goal)) * 100) +
                  "%"
                : ""),
          )}
          {a.week && text("Weekly goal · " + a.week + " reading days")}
        </View>
        {!!tbr.length && cards("Up next", tbr)}
        {!!favs.length && cards("Favourites", favs, () => go("Favourites"))}
        {!!done.length && cards("Recently completed", done)}
        {btn("Sign out", () => void run(logout))}
      </>
    );
  }
  function multi() {
    return marked.length ? (
      <View style={section}>
        {title(marked.length + " selected", 20)}
        <View style={row}>
          {btn("Cancel", () => mark([]))}
          {btn("Favourite", () =>
            batch(marked, "favorite", { favorite: true }),
          )}
          {btn("Unfavourite", () =>
            batch(marked, "favorite", { favorite: false }),
          )}
          {choices.map((s) =>
            btn(status(s), () => batch(marked, "status", { readingStatus: s })),
          )}
          {shelfButtons(marked)}
          {btn("Remove", () => confirm(marked))}
        </View>
      </View>
    ) : null;
  }
  function library() {
    const perRow =
      view === "List"
        ? 1
        : view === "Spines"
          ? Math.max(
              3,
              Math.floor(Math.min(width - (wide ? 260 : 44), 850) / 55),
            )
          : Math.max(
              2,
              Math.floor(Math.min(width - (wide ? 260 : 44), 850) / 142),
            );
    return (
      <FlatList
        key={view + perRow}
        data={entries}
        numColumns={perRow}
        initialNumToRender={8}
        windowSize={6}
        keyExtractor={(b) => b.id}
        keyboardShouldPersistTaps="handled"
        contentContainerStyle={{ gap: 9, paddingBottom: 24 }}
        ListHeaderComponent={
          <View style={{ gap: 11 }}>
            {title(group?.name || page, 32)}
            <View style={row}>
              {["Spines", "Covers", "List"].map((v) =>
                btn(v, () => arrange({ ...layout, view_mode: v }), v === view),
              )}
              {btn("Filter & sort", () => filters(!showFilters), showFilters)}
            </View>
            {searchBar}
            {showFilters && (
              <>
                <View style={row}>
                  {["All", ...choices, "Favourites", ...formats].map((s) =>
                    btn(status(s), () => narrow(s), filter === s),
                  )}
                </View>
                {text("ORDER BY", true)}
                <View style={row}>
                  {sorts.map((s) => btn(s, () => order(s), sort === s))}
                </View>
              </>
            )}
            <View style={row}>
              {text(
                entries.length +
                  (entries.length === 1 ? " book · " : " books · ") +
                  status(filter) +
                  " · " +
                  sort,
                true,
              )}
              {page !== "Favourites" &&
                btn("Favourites", () => go("Favourites"))}
              {btn("Trash", () => go("Trash"))}
            </View>
            {view === "Spines" && entries.length > 0 && room(entries)}
            {!!entries.length && text("Hold a book to select several.", true)}
            {multi()}
          </View>
        }
        ListEmptyComponent={text("No books match this view.")}
        renderItem={({ item: b }) => {
          if (view === "List") return card(b);
          const spine = view === "Spines",
            on = selected.includes(b.id);
          const toggleItem = () =>
            mark((old) =>
              old.includes(b.id)
                ? old.filter((v) => v !== b.id)
                : [...old, b.id],
            );
          return (
            <Pressable
              accessible
              accessibilityRole="button"
              accessibilityLabel={b.title + ", " + meta(b)}
              onPress={() => (selected.length ? toggleItem() : open(b))}
              onLongPress={toggleItem}
              style={{
                alignItems: "center",
                justifyContent: "flex-start",
                width: `${100 / perRow}%`,
                padding: spine ? 1 : 5,
                backgroundColor: on ? c.brass : "transparent",
                borderBottomColor: c.wood,
                borderBottomWidth: spine ? 10 : 0,
              }}
            >
              {spine ? (
                <View
                  style={{
                    height: 190,
                    width: "95%",
                    justifyContent: "center",
                    alignItems: "center",
                    backgroundColor: binding(b.id),
                    borderWidth: 2,
                    borderRadius: 4,
                    borderColor: "#ffffff22",
                  }}
                >
                  <Text
                    style={{
                      width: 146,
                      transform: [{ rotate: "90deg" }],
                      textAlign: "center",
                      fontFamily: "Title",
                      color: "#f9eac8",
                      fontSize: 16,
                    }}
                    numberOfLines={1}
                  >
                    {b.title}
                  </Text>
                  <Text
                    style={{
                      position: "absolute",
                      bottom: 3,
                      color: "#f7d38f",
                    }}
                  >
                    {b.favorite ? "♥ " : ""}
                    {b.readingStatus === "COMPLETED"
                      ? "✦"
                      : b.readingStatus === "DNF"
                        ? "DNF"
                        : b.readingStatus === "TO_READ"
                          ? "◇"
                          : "▮"}
                  </Text>
                </View>
              ) : (
                <>
                  <Jacket
                    book={b}
                    token={token}
                    width={Math.min(120, Math.floor((width - 70) / perRow))}
                  />
                  {title(b.title, 17)}
                  {text(b.author, true)}
                  {text(status(b.readingStatus), true)}
                </>
              )}
            </Pressable>
          );
        }}
      />
    );
  }
  function recommendations() {
    const list = editions.filter((e) => !data.hidden.includes(e.key));
    return (
      <>
        {lookup && text(lookup)}
        {lookup &&
          !lookup.includes("Searching") &&
          btn("Retry search", () => refresh(tick + 1))}
        {list.map((e) => {
          const b = duplicate(data.books, {
            ...e,
            cover: String(e.cover),
            edition: e.key,
          });
          return (
            <View key={e.key} style={section}>
              <Pressable
                onPress={() => (b ? open(b) : adopt(e))}
                style={{ ...row, flexWrap: "nowrap" }}
              >
                <Jacket
                  book={sample({
                    ...blank(),
                    ...e,
                    cover: String(e.cover),
                    edition: e.key,
                  })}
                  token={token}
                  width={78}
                />
                <View style={{ flex: 1 }}>
                  {title(e.title, 21)}
                  {text(e.author)}
                  {text([e.key, e.isbn].filter(Boolean).join(" · "), true)}
                </View>
              </Pressable>
              <View style={row}>
                {btn(
                  b ? "In library" : "Review edition",
                  () => (b ? open(b) : adopt(e)),
                  true,
                )}
                {btn(
                  "Not interested",
                  () =>
                    void run(async () => {
                      await api("/library/feedback", token, {
                        edition: e.key,
                        hide: true,
                      });
                      await reload();
                    }),
                )}
              </View>
            </View>
          );
        })}
        {!!data.hidden.length &&
          btn(
            "Restore hidden recommendations",
            () =>
              void run(async () => {
                for (const edition of data.hidden)
                  await api("/library/feedback", token, {
                    edition,
                    hide: false,
                  });
                await reload();
              }),
          )}
      </>
    );
  }
  function sample(d: Draft): Book {
    return {
      id: "",
      title: d.title || "",
      author: d.author || "",
      totalPages: Number(d.totalPages),
      details: { formats: d.formats, cover: d.cover },
      publisher: d.publisher,
      isbn: d.isbn,
    } as Book;
  }
  function switchStatus(b: Book, s: Status) {
    if (s === b.readingStatus) {
      notify("Already " + status(s));
      return;
    }
    if (s === "COMPLETED") {
      setCompletionBook(b);
      setCompletionPage(b.currentPage);
      setCompletionTotal(b.totalPages);
      return;
    }
    if (s === "DNF") {
      editor({ ...edit(b), readingStatus: "DNF" }, b);
      return;
    }
    if (
      s === "TO_READ" ||
      (s === "CURRENTLY_READING" &&
        ["COMPLETED", "DNF"].includes(b.readingStatus))
    ) {
      revision(b.revision);
      target(s);
      go("Transition");
      return;
    }
    action(b, "status", { readingStatus: s });
  }
  function transitionTo(restart: boolean) {
    if (!current) return;
    void run(async () => {
      await mutate(current, "status", {
        readingStatus: transition,
        restart,
        revision: version,
      });
      await reload();
      pop();
    });
  }
  function requestErase(path: string, name: string) {
    askErase({ path, name });
    confirmName("");
    go("Erase");
  }
  function details(b: Book) {
    const related = data.books.filter(
      (v) => v.id !== b.id && v.series && clean(v.series) === clean(b.series),
    );
    return (
      <>
        {title(b.title, 34)}
        {text(b.author)}
        <Volume
          key={b.id + b.coverUpdatedAt}
          book={b}
          dark={dark}
          token={token}
          reduce={reduce}
        />
        <View style={row}>
          {btn(
            b.favorite ? "♥ Favourited" : "♡ Favourite",
            () => favorite(b),
            b.favorite,
          )}
          {btn("Edit book", () => editor(edit(b), b))}
          {btn("Update progress", () => editor(edit(b), b), true)}
        </View>
        <View style={section}>
          {location(b)}
          <View style={row}>
            {choices.map((s) =>
              btn(status(s), () => switchStatus(b, s), b.readingStatus === s),
            )}
          </View>
          {b.readingStatus === "DNF" && b.reason && text(b.reason)}
          {btn("Reading history", () => inspect(b, "History"))}
        </View>
        {!!b.description && text(b.description)}
        {[
          "series",
          "seriesNumber",
          "edition",
          "publisher",
          "publicationDate",
          "isbn",
          "genre",
          "language",
          "tags",
        ].map((k) => {
          const v = edit(b)[k];
          return v ? (
            <View key={k}>
              {text(fieldName(k).toUpperCase(), true)}
              {text(v)}
            </View>
          ) : null;
        })}
        {b.stars != null && text(b.stars + " ★  " + (b.review || ""))}
        <View style={row}>
          {btn("Rate & review", () => inspect(b, "Review"))}
          {btn("Book Journal", () => {
            setJournalBook(b);
            go("Journal");
          })}
          {b.readingStatus === "COMPLETED" &&
            btn("Illustrated Review", () => {
              setReviewBook(b);
              setEditingReview(undefined);
              go("ReviewStudio");
            }, true)}
          {btn("Import ebook", () => {
            setImportTargetBook(b);
            setImportModalOpen(true);
          })}
          {btn("Manage files", () => inspect(b, "Files"))}
          {btn("Reader settings", () => {
            choose(b.id);
            go("CustomizeReader");
          })}
          {resumeButtons(b)}
          {btn(
            "Share",
            () =>
              void run(async () => {
                const value = [b.title, b.author, b.isbn]
                  .filter(Boolean)
                  .join(" · ");
                if (Platform.OS === "web") {
                  if (navigator.share) await navigator.share({ text: value });
                  else {
                    await navigator.clipboard.writeText(value);
                    notify("Book details copied");
                  }
                } else await Share.share({ message: value });
              }),
          )}
        </View>
        {title("Shelves", 22)}
        <View style={row}>
          {shelfButtons([b])}
          {btn("Manage shelves", () => go("Shelves"))}
        </View>
        {!!related.length &&
          cards("In this series", select(related, "", "All", "Series order"))}
        {btn("Remove from library", () => confirm([b]))}
      </>
    );
  }
  function editForm() {
    const match = !id && duplicate(data.books, draft);
    const field = (k: string) =>
      input(
        fieldName(k) +
          (["publicationDate", "startedAt", "completedAt"].includes(k)
            ? " · YYYY-MM-DD"
            : ""),
        draft[k],
        (v) => update(k, v),
        k === "description"
          ? 10000
          : k === "title"
            ? 500
            : k === "isbn"
              ? 20
              : k === "reason"
                ? 100
                : 255,
        k === "description",
      );
    return (
      <>
        {field("title")}
        {field("author")}
        {btn("Unknown Author", () => update("author", "Unknown Author"))}
        {text("FORMATS", true)}
        <View style={row}>
          {formats.map((f) =>
            btn(
              f,
              () => update("formats", toggle(draft.formats, f)),
              draft.formats.split("|").includes(f),
            ),
          )}
        </View>
        {text("STATUS", true)}
        <View style={row}>
          {choices.map((s) =>
            btn(
              status(s),
              () => update("readingStatus", s),
              draft.readingStatus === s,
            ),
          )}
        </View>
        {draft.readingStatus === "DNF" && (
          <>
            {field("reason")}
            <Volume
              freeze
              book={sample(draft)}
              token={token}
              dark={dark}
              reduce={reduce}
            />
            {text("Frozen preview · save to update your reading status", true)}
          </>
        )}
        {field("currentPage")}
        {field("totalPages")}
        {draft.formats.includes("Audiobook") && (
          <>
            {field("seconds")}
            {field("audioDurationSeconds")}
          </>
        )}
        {field("startedAt")}
        {draft.readingStatus === "COMPLETED" && field("completedAt")}
        {[
          "chapter",
          "location",
          "isbn",
          "publisher",
          "edition",
          "publicationDate",
          "language",
          "series",
          "seriesNumber",
          "genre",
          "tags",
          "description",
        ].map(field)}
        {!!data.shelves.length && (
          <>
            {text("ADD TO SHELF", true)}
            <View style={row}>
              {data.shelves
                .filter((s) => !s.bookIds.includes(id))
                .map((s) =>
                  btn(
                    s.name,
                    () => update("shelf", s.id === draft.shelf ? "" : s.id),
                    draft.shelf === s.id,
                    s.id,
                  ),
                )}
            </View>
          </>
        )}
        {upload && text(upload.map((f) => f.name).join(" · "))}
        {match && !separate ? (
          <View style={section}>
            {title("Already in your library", 21)}
            {text(match.title + " · " + match.author)}
            {btn("Open existing book", () => {
              choose(match.id);
              stack(["Library", "Details"]);
            })}
            {btn("Attach another format", () =>
              editor(
                {
                  ...edit(match),
                  formats: [
                    ...new Set([
                      ...match.details.formats.split("|"),
                      ...draft.formats.split("|"),
                    ]),
                  ].join("|"),
                },
                match,
                upload,
              ),
            )}
            {(!draft.isbn || isbn(draft.isbn) !== isbn(match.isbn)) &&
              btn("Add another edition", () => another(true))}
          </View>
        ) : (
          btn(
            "Preview book",
            () => {
              try {
                payload(draft);
                go("Preview");
              } catch (e) {
                fail(message(e));
              }
            },
            true,
          )
        )}
      </>
    );
  }
  function importForm() {
    const [headers, ...lines] = csv;
    if (!headers) return null;
    const seen = new Set<string>();
    const records = lines.map((values) => {
      const d = blank();
      headers.forEach((h, i) => {
        if (mapping[h]) d[mapping[h]] = values[i].trim();
      });
      try {
        const body = payload(d),
          key = isbn(d.isbn) || clean(d.title + " " + d.author);
        if (seen.has(key) || duplicate(data.books, d))
          return { d, error: "Already listed" };
        seen.add(key);
        return { d, body };
      } catch (e) {
        return { d, error: message(e) };
      }
    });
    const valid = records.filter((r) => r.body);
    return (
      <>
        {text(
          "Match each column to a field. Tap the selected field again to ignore it.",
        )}
        {headers.map((h) => (
          <View key={h} style={section}>
            {title(h, 19)}
            <ScrollView horizontal contentContainerStyle={row}>
              {fields.map((k) =>
                btn(
                  fieldName(k),
                  () => map({ ...mapping, [h]: mapping[h] === k ? "" : k }),
                  mapping[h] === k,
                ),
              )}
            </ScrollView>
          </View>
        ))}
        {text(
          valid.length +
            " of " +
            records.length +
            " rows ready. Physical · Want to read",
        )}
        {records.slice(0, 25).map((r, i) => (
          <View key={i}>
            {text(
              i +
                2 +
                ". " +
                (r.d.title || "Untitled") +
                " · " +
                (r.error || r.d.author),
            )}
          </View>
        ))}
        {records.length > 25 && text("Showing the first 25 rows.")}
        {summary && text(summary)}
        {!!valid.length &&
          btn(
            "Import " + valid.length + " books",
            () =>
              void run(async () => {
                let ok = 0,
                  failed = 0;
                for (const r of valid) {
                  try {
                    await mutate(undefined, "save", r.body);
                    ok++;
                  } catch (e) {
                    failed++;
                    if (message(e).includes("Session expired")) throw e;
                  }
                  report(
                    ok +
                      " added · " +
                      failed +
                      " failed · " +
                      (valid.length - ok - failed) +
                      " remaining",
                  );
                }
                await reload();
              }),
            true,
          )}
      </>
    );
  }
  function body() {
    switch (page) {
      case "Home":
        return home();
      case "Profile":
        return (
          <>
            <Portrait name={a.avatar} />
            {title(a.display)}
            {a.username && text("@" + a.username)}
            {a.bio && text(a.bio)}
            {text(a.name)}
            {text([a.room, a.season, a.pet].filter(Boolean).join(" · "))}
            <View style={row}>
              {btn("Reader & Environment", () => go("CustomizeReader"))}
              {btn("Reading Sessions & Timer", () => {
                setSessionsBook(undefined);
                go("Sessions");
              })}
              {btn("Illustrated Review Collection", () =>
                go("ReviewCollection"),
              )}
            </View>
            {btn("Sign out", () => void run(logout))}
            {recovery}
          </>
        );
      case "Shelves":
        return (
          <>
            <View style={row}>
              {btn("Home widget", () => setStudio("home"), studio === "home")}
              {data.shelves.map((s) =>
                btn(s.name, () => setStudio(s.id), studio === s.id, s.id),
              )}
            </View>
            <Studio
              key={studio}
              shelf={studio}
              token={token}
              a={a}
              dark={dark}
              reduce={reduce}
              books={
                studio === "home"
                  ? sorted
                  : sorted.filter((b) =>
                      data.shelves
                        .find((s) => s.id === studio)
                        ?.bookIds.includes(b.id),
                    )
              }
              approved={(scene) => {
                if (studio === "home") showApproved(scene);
              }}
              open={open}
            />
            {title("Reading collections", 22)}
            <View style={row}>
              {(
                ["CURRENTLY_READING", "TO_READ", "COMPLETED", "DNF"] as const
              ).map((status) =>
                btn(
                  statuses[status] +
                    " · " +
                    sorted.filter((b) => b.readingStatus === status).length,
                  () => {
                    go("Library");
                    narrow(status);
                  },
                ),
              )}
            </View>
            {data.shelves.map((s) => (
              <View key={s.id} style={section}>
                {title(s.name)}
                {text(s.bookIds.length + " books")}
                {btn("Open shelf", () => viewShelf(s.id))}
              </View>
            ))}
            {input("New shelf name", shelfName, rename)}
            {btn(
              "Create shelf",
              () =>
                void run(async () => {
                  if (!shelfName.trim()) throw Error("Enter a shelf name.");
                  await api("/shelves", token, { name: shelfName.trim() });
                  rename("");
                  await reload();
                }),
              true,
            )}
          </>
        );
      case "Alerts":
        return (
          <>
            {!data.alerts.length && text("No notifications yet.")}
            {data.alerts.map((n) => (
              <View key={n.id} style={section}>
                {title(n.title, 20)}
                {text(n.body)}
                {!n.is_read &&
                  btn(
                    "Mark read",
                    () =>
                      void run(async () => {
                        await api(
                          "/notifications/" + n.id + "/read",
                          token,
                          {},
                        );
                        await reload();
                      }),
                  )}
              </View>
            ))}
          </>
        );
      case "Activity":
        return (
          <>
            {title(streak(data.activity) + " day streak")}
            {!data.activity.length &&
              text("Reading and listening sessions will appear here.")}
            {data.activity.slice(0, 90).map((d) => (
              <View key={d.day} style={section}>
                {text(d.day, true)}
                {text(
                  d.pages_read +
                    " pages · " +
                    d.epub_locations +
                    " ebook locations · " +
                    d.chapters_listened +
                    " chapters",
                )}
                {text(
                  duration(d.reading_seconds) +
                    " reading · " +
                    duration(d.listening_seconds) +
                    " listening",
                )}
              </View>
            ))}
          </>
        );
      case "Search":
        return (
          <>
            {searchBar}
            <View style={row}>
              {["All", "My Library", "Discover"].map((v) =>
                btn(v, () => source(v), scope === v),
              )}
            </View>
            {scope !== "Discover" && (
              <>
                {title("My library · " + entries.length, 22)}
                {entries.slice(0, 25).map(card)}
                {entries.length > 25 &&
                  btn("All matches", () => {
                    go("Library");
                    type(query);
                  })}
              </>
            )}
            {scope !== "My Library" && (
              <>
                {title("Catalogue", 22)}
                {phrase.length < 3
                  ? text("Enter at least three characters.")
                  : recommendations()}
              </>
            )}
          </>
        );
      case "Discover":
      case "Browse":
        return (
          <>
            {page === "Discover" && (
              <>
                {room(sorted.filter((b) => b.favorite))}
                {title("Explore by subject")}
                <View style={row}>
                  {[
                    ...new Set([
                      ...data.books
                        .map((b) => b.details.genre)
                        .filter((v): v is string => !!v),
                      "Fantasy",
                      "Classics",
                      "Romance",
                      "Mystery",
                      "History",
                      "Science",
                    ]),
                  ]
                    .slice(0, 12)
                    .map((s) =>
                      btn(s, () => {
                        browse(s);
                        go("Browse");
                      }),
                    )}
                </View>
              </>
            )}
            {title("Explore " + seed, 23)}
            {text(
              topic
                ? "Selected subject"
                : data.books.some((b) => b.favorite)
                  ? "Based on your library"
                  : "Open Library catalogue",
              true,
            )}
            {recommendations()}
            {btn("Refresh catalogue", () => refresh(tick + 1))}
          </>
        );
      case "Add":
        return (
          <>
            {title("How would you like to add it?", 23)}
            {btn(
              "Search for a book",
              () => {
                go("Search");
                source("Discover");
              },
              true,
            )}
            {btn("Scan ISBN barcode", () => go("Scan"))}
            {btn("Import ebook (Inspect & Match)", () => {
              setImportTargetBook(undefined);
              setImportModalOpen(true);
            }, true)}
            {btn("Import ebook (Quick)", () =>
              void run(() => selectFile("Ebook")),
            )}
            {btn(
              "Import audiobook",
              () => void run(() => selectFile("Audiobook")),
            )}
            {btn(
              "Import collection · CSV",
              () => void run(() => selectFile("CSV")),
            )}
            {btn("Add manually", () => editor())}
          </>
        );
      case "Scan":
        return (
          <>
            {permission?.granted ? (
              <CameraView
                style={{ height: 300 }}
                facing="back"
                barcodeScannerSettings={{ barcodeTypes: ["ean13"] }}
                onMountError={() =>
                  fail("Camera unavailable. Enter the ISBN instead.")
                }
                onBarcodeScanned={({ data: code }) => {
                  if (!scanned.current && validIsbn(code)) {
                    scanned.current = true;
                    go("Search");
                    type(code);
                    source("Discover");
                  }
                }}
              />
            ) : permission?.canAskAgain === false ? (
              text(
                "Camera access denied. Enable it in settings or enter the ISBN instead.",
              )
            ) : (
              btn(
                "Allow camera",
                () =>
                  void run(async () => {
                    await ask();
                  }),
              )
            )}
            {btn("Enter ISBN instead", () => go("Search"))}
          </>
        );
      case "Edit":
        return editForm();
      case "Import":
        return importForm();
      case "Discard":
        return (
          <>
            {title("Discard unsaved changes?")}
            {btn("Keep editing", () => pop(), true)}
            {btn("Discard changes", () => {
              pick(undefined);
              pop(2);
            })}
          </>
        );
      case "Preview":
        return (
          <>
            {title(draft.title)}
            {text(draft.author)}
            <Volume
              book={sample(draft)}
              token={token}
              dark={dark}
              reduce={reduce}
            />
            {text(
              [
                draft.edition,
                draft.isbn,
                draft.formats,
                status(draft.readingStatus),
              ]
                .filter(Boolean)
                .join(" · "),
            )}
            {btn(id ? "Save changes" : "Add to library", save, true)}
            {btn("Keep editing", () => pop())}
          </>
        );
      case "Details":
        return current
          ? details(current)
          : text("This book is no longer available. Check Trash.");
      case "Review":
        return (
          current && (
            <>
              <View style={row}>
                {Array.from({ length: 11 }, (_, index) => index / 2).map((i) =>
                  btn(i + " ★", () => rate(i), stars >= i),
                )}
              </View>
              {input("Your review", review, comment, 12000, true)}
              {(current.stars != null || !!current.review) &&
                btn("Remove review", () => go("Remove review"))}
              {btn(
                "Save review",
                () =>
                  void run(async () => {
                    await mutate(current, "review", {
                      stars,
                      review,
                      revision: version,
                    });
                    await reload();
                    pop();
                  }),
                true,
              )}
            </>
          )
        );
      case "Transition":
        return (
          current && (
            <>
              {title(current.title)}
              {text(
                "Change from " +
                  status(current.readingStatus) +
                  " to " +
                  status(transition) +
                  "?",
              )}
              {current.readingStatus === "COMPLETED" &&
              transition === "CURRENTLY_READING" ? (
                btn("Begin reread", () => transitionTo(true), true)
              ) : (
                <>
                  {btn(
                    transition === "TO_READ"
                      ? "Keep progress"
                      : "Resume from previous position",
                    () => transitionTo(false),
                    true,
                  )}
                  {btn("Start again", () => transitionTo(true))}
                </>
              )}
              {btn("Cancel", () => pop())}
            </>
          )
        );
      case "Remove review":
        return (
          current && (
            <>
              {text("Remove this edition’s current rating and review?")}
              {btn("Cancel", () => pop())}
              {btn(
                "Confirm removal",
                () =>
                  void run(async () => {
                    await mutate(current, "removeReview", {
                      revision: version,
                    });
                    await reload();
                    pop(2);
                  }),
                true,
              )}
            </>
          )
        );
      case "Erase":
        return (
          erase && (
            <>
              {title(erase.name)}
              {text(
                "This permanently deletes " +
                  (erase.path.endsWith("/permanent")
                    ? "this book and its associated data"
                    : erase.path.includes("/jacket/")
                      ? "this artwork only"
                      : "this attached file only") +
                  ". This cannot be undone. Type DELETE to confirm.",
              )}
              {input("Confirmation", confirmation, confirmName, 6)}
              {btn("Cancel", () => pop(), true)}
              {confirmation === "DELETE" &&
                btn(
                  "Delete permanently",
                  () =>
                    void run(async () => {
                      await api(
                        erase.path,
                        token,
                        undefined,
                        undefined,
                        false,
                        "DELETE",
                      );
                      if (current && !erase.path.endsWith("/permanent"))
                        attach(
                          await api("/books/" + current.id + "/files", token),
                        );
                      recover([]);
                      await reload();
                      pop();
                    }),
                )}
            </>
          )
        );
      case "History":
        return (
          <>
            {cycles.map((cycle) => (
              <View key={cycle.id} style={section}>
                {title("Previous reading", 21)}
                {text(
                  [cycle.started_at, cycle.completed_at]
                    .filter(Boolean)
                    .join(" – "),
                )}
                {text(
                  status(cycle.previous_status) +
                    " · page " +
                    cycle.page_number,
                )}
                {cycle.stars != null &&
                  text(cycle.stars + " ★ " + (cycle.review || ""))}
              </View>
            ))}
            {!events.length && text("No previous status changes.")}
            {events.map((e) => (
              <View key={e.id} style={section}>
                {text(e.changedAt.slice(0, 10), true)}
                {text(status(e.newStatus) + " · page " + (e.currentPage || 0))}
              </View>
            ))}
          </>
        );
      case "ReadingHub":
        return (
          <ReadingHub
            token={token}
            userId={userId}
            dark={dark}
            a={a}
            books={data.books}
            activity={data.activity}
            onOpenDetails={open}
            onOpenReader={(b, f, mode, anchor) => {
              if (f) openHybridFile(b, f, mode, anchor);
              else resume(b, false, mode, anchor);
            }}
            onOpenBookJournal={(b) => {
              setJournalBook(b);
              go("Journal");
            }}
            onOpenJournalHome={() => {
              setJournalBook(undefined);
              go("Journal", true);
            }}
            onOpenSessions={(b) => {
              setSessionsBook(b);
              go("Sessions");
            }}
            onOpenCustomize={() => go("CustomizeReader")}
            onOpenImport={(targetBook) => {
              setImportTargetBook(targetBook);
              setImportModalOpen(true);
            }}
            onOpenFiles={(b) => inspect(b, "Files")}
            onUpdateProgress={(b) => editor(edit(b), b)}
            onChangeStatus={(b, s) => switchStatus(b, s)}
          />
        );
      case "CustomizeReader": {
        const activeTarget = current;
        const effective =
          (activeTarget && bookPrefsMap[activeTarget.id]) || prefs;
        return (
          <CustomizeReader
            dark={dark}
            prefs={effective}
            activeBook={activeTarget}
            hasBookOverride={!!(activeTarget && bookPrefsMap[activeTarget.id])}
            phaseCFigure={approved?.figure}
            onSaveGlobal={saveGlobalPrefs}
            onSaveForBook={saveBookPrefs}
            onClearBookOverride={clearBookPrefs}
            onBack={back}
          />
        );
      }
      case "Journal":
        return (
          <JournalApp
            token={token}
            userId={userId}
            dark={dark}
            books={data.books}
            prefs={prefs}
            selectedBook={journalBook}
            onSelectBook={setJournalBook}
            onUpdatePrefs={(next) => void saveGlobalPrefs(next)}
            onOpenReaderAt={(b, anchor) => resume(b, false, undefined, anchor)}
            onOpenImport={(b) => {
              setImportTargetBook(b);
              setImportModalOpen(true);
            }}
            onOpenReviewCollection={() => go("ReviewCollection")}
            onOpenReviewStudio={(b, existing) => {
              setReviewBook(b);
              setEditingReview(existing);
              go("ReviewStudio");
            }}
          />
        );
      case "Sessions":
        return (
          <ReadingSessionsScreen
            token={token}
            dark={dark}
            books={data.books}
            selectedBook={sessionsBook || current}
            hapticEnabled={prefs.hapticFeedback}
            onRefreshLibrary={reload}
            onTriggerComplete={(b) => {
              setCompletionBook(b);
              setCompletionPage(b.currentPage);
              setCompletionTotal(b.totalPages);
            }}
            onTriggerDnf={(b) => switchStatus(b, "DNF")}
            onOpenBookJournal={(b) => {
              setJournalBook(b);
              go("Journal");
            }}
          />
        );
      case "ReviewCollection":
        return (
          <ReviewCollection
            token={token}
            dark={dark}
            books={data.books}
            onOpenStudio={(b, existing) => {
              setReviewBook(b);
              setEditingReview(existing);
              go("ReviewStudio");
            }}
            onBack={back}
          />
        );
      case "ReviewStudio":
        return (
          reviewBook && (
            <IllustratedReviewStudio
              token={token}
              dark={dark}
              book={reviewBook}
              existingReview={editingReview}
              aiConsentGranted={aiConsentGranted}
              onGrantAiConsent={() => setAiConsentGranted(true)}
              onSaved={async (saved) => {
                setEditingReview(saved);
                await reload();
              }}
              onBack={back}
            />
          )
        );
      case "Read":
        return (
          current &&
          activeFile && (
            <Reader
              file={activeFile}
              token={token}
              bookId={current.id}
              dark={dark}
              top={() => scroll.current?.scrollTo({ y: 0, animated: false })}
            />
          )
        );
      case "Files":
        return (
          current && (
            <>
              {title(current.title)}
              {files.map((f) => (
                <View key={f.id} style={section}>
                  {text(f.fileName)}
                  {btn(audioFile(f) ? "Listen" : "Read text", () =>
                    readFile(f),
                  )}
                  {btn("Remove attached file", () =>
                    requestErase(
                      "/books/" + current.id + "/files/" + f.id,
                      f.fileName,
                    ),
                  )}
                  {text(
                    f.fileFormat +
                      " · " +
                      Math.ceil(f.fileSizeBytes / 1024) +
                      " KB",
                    true,
                  )}
                </View>
              ))}
              {!files.length &&
                text(
                  "No files attached. Choose an ebook or audio file to attach.",
                )}
              {btn("Attach file", () => void run(() => selectFile("file")))}
              <Artwork
                book={current}
                token={token}
                dark={dark}
                run={run}
                reload={reload}
                busy={busy}
                remove={requestErase}
              />
              {btn(
                "Upload front cover",
                () => void run(() => selectFile("cover")),
              )}
            </>
          )
        );
      case "Remove":
        return (
          <>
            {pending.length === 1 && (
              <Volume
                book={pending[0]}
                token={token}
                dark={dark}
                reduce={reduce}
                removing
              />
            )}
            {title(
              pending.length === 1
                ? pending[0].title
                : pending.length + " books",
            )}
            {text(
              "Move to Trash for 30 days. The book and its attachments may be permanently deleted after that period. You can restore it before then.",
            )}
            {btn("Keep in library", () => pop(), true)}
            {btn("Move to Trash", () => batch(pending, "trash"))}
          </>
        );
      case "Trash":
        return (
          <>
            {!data.deleted.length && text("Trash is empty.")}
            {data.deleted.map((b) => (
              <View key={b.id} style={section}>
                {title(b.title, 21)}
                {text(b.author)}
                {btn("Restore book", () => batch([b], "restore"))}
                {btn("Permanently delete", () =>
                  requestErase("/books/" + b.id + "/permanent", b.title),
                )}
              </View>
            ))}
          </>
        );
    }
  }
  const navigation = (
    <View
      style={{
        flexDirection: wide ? "column" : "row",
        justifyContent: wide ? "flex-start" : "space-around",
        gap: wide ? 8 : 0,
        paddingVertical: 8,
        borderTopWidth: wide ? 0 : 1,
        borderColor: c.line,
        backgroundColor: c.bg,
        width: wide ? 158 : "100%",
      }}
    >
      {wide && title("Booklynn", 29)}
      {tabs.map((t) => (
        <Pressable
          key={t}
          disabled={busy}
          accessibilityRole="tab"
          accessibilityState={{ selected: t === page }}
          onPress={() => {
            if (page === "Edit" && JSON.stringify(draft) !== original) {
              go("Discard");
              return;
            }
            if (t === "Discover") browse("");
            go(t, true);
          }}
          style={{
            minHeight: 46,
            justifyContent: "center",
            alignItems: wide ? "flex-start" : "center",
            borderRadius: 8,
            paddingHorizontal: wide ? 12 : 3,
            backgroundColor: page === t ? c.accent : "transparent",
          }}
        >
          <Text
            style={{
              fontFamily: "Body",
              fontSize: wide ? 15 : width < 370 ? 11 : 12,
              color: page === t ? "#fff8ed" : c.body,
            }}
          >
            {tabLabels[t] || t}
          </Text>
        </Pressable>
      ))}
    </View>
  );
  const guard =
    ["Transition", "Erase", "Remove review"].includes(page) ||
    page === "Edit" ||
    page === "Remove" ||
    page === "Preview" ||
    page === "Discard" ||
    page === "Review" ||
    page === "HybridReader";
  const flexScreen = [
    "ReadingHub",
    "CustomizeReader",
    "Journal",
    "Sessions",
    "ReviewCollection",
    "ReviewStudio",
  ].includes(page);
  if (page === "HybridReader" && current && activeFile) {
    const activePrefs = bookPrefsMap[current.id] || prefs;
    return (
      <GestureHandlerRootView style={{ flex: 1 }}>
        <SafeAreaView style={{ flex: 1, backgroundColor: c.bg }}>
          <HybridReader
            book={current}
            file={activeFile}
            token={token}
            userId={userId}
            dark={dark}
            reduceMotion={!!reduce}
            prefs={activePrefs}
            phaseCFigure={approved?.figure}
            initialMode={readerMode}
            initialAnchor={readerAnchor}
            onUpdatePrefs={(next) => void saveGlobalPrefs(next)}
            onExit={() => {
              void reload();
              pop();
            }}
            onOpenCustomize={() => go("CustomizeReader")}
            onOpenJournal={(b) => {
              setJournalBook(b);
              go("Journal");
            }}
            onOpenSessions={(b) => {
              setSessionsBook(b);
              go("Sessions");
            }}
            onRequestComplete={(b, p, tp) => {
              setCompletionBook(b);
              setCompletionPage(p);
              setCompletionTotal(tp);
            }}
            onRegisterPhaseE={(bridge) => {
              phaseEBridgeRef.current = bridge;
            }}
          />
          <CompletionModal
            visible={!!completionBook}
            dark={dark}
            book={completionBook}
            initialPage={completionPage}
            initialTotalPages={completionTotal}
            onConfirmComplete={async (b, completedAt, nextStars, nextReview) => {
              await mutate(b, "status", {
                readingStatus: "COMPLETED",
                completedAt,
                stars: nextStars > 0 ? nextStars : undefined,
                review: nextReview || undefined,
              });
              await reload();
            }}
            onCreateIllustratedReview={(b) => {
              setCompletionBook(undefined);
              setReviewBook(b);
              setEditingReview(undefined);
              go("ReviewStudio");
            }}
            onClose={() => setCompletionBook(undefined)}
          />
        </SafeAreaView>
      </GestureHandlerRootView>
    );
  }
  return (
    <GestureHandlerRootView style={{ flex: 1 }}>
      <SafeAreaView style={{ flex: 1, backgroundColor: c.bg }}>
        <KeyboardAvoidingView
          behavior={Platform.OS === "ios" ? "padding" : undefined}
          style={{
            flex: 1,
            flexDirection: wide ? "row" : "column",
            alignSelf: "center",
            maxWidth: 1120,
            width: "100%",
            gap: wide ? 28 : 0,
            paddingHorizontal: wide ? 22 : 0,
          }}
        >
          {wide && !guard && navigation}
          <View style={{ flex: 1, paddingHorizontal: wide ? 6 : 15 }}>
            <View
              style={{
                ...row,
                justifyContent: "space-between",
                paddingVertical: 8,
              }}
            >
              {!tabs.includes(page) || trail.length > 1
                ? btn("‹ Back", back)
                : wide
                  ? text(a.name, true)
                  : title("Booklynn", 21)}
              <View style={{ ...row, gap: 5 }}>
                {!guard && (
                  <>
                    {btn("Search", () => go("Search"))}
                    {btn("+", () => go("Add"), true)}
                    {btn(
                      data.alerts.some((n) => !n.is_read)
                        ? "● Alerts"
                        : "Alerts",
                      () => go("Alerts"),
                    )}
                  </>
                )}
                {btn(dark ? "☀" : "☾", theme)}
              </View>
            </View>
            {busy && <ActivityIndicator color={c.green} />}
            {error && (
              <View accessibilityRole="alert" style={row}>
                <View style={{ flex: 1 }}>{text(error)}</View>
                {btn("Refresh", () => void run(reload))}
                {btn("×", () => fail(""))}
              </View>
            )}
            {!!notice && (
              <Pressable
                onPress={() => notify("")}
                style={{ padding: 8, backgroundColor: c.well }}
              >
                {text(notice)}
              </Pressable>
            )}
            {undo.length > 0 && (
              <View style={row}>
                {text("Moved to Trash")}
                {btn("Undo", () =>
                  batch(
                    data.deleted.filter((b) => undo.includes(b.id)),
                    "restore",
                  ),
                )}
                {btn("Dismiss", () => recover([]))}
              </View>
            )}
            {!ready && !error ? (
              <ActivityIndicator color={c.accent} />
            ) : !ready ? (
              btn("Sign out", () => void run(logout))
            ) : page === "Library" || page === "Favourites" ? (
              library()
            ) : flexScreen ? (
              <View style={{ flex: 1, overflow: "hidden", paddingBottom: 8 }}>{body()}</View>
            ) : (
              <ScrollView
                ref={scroll}
                keyboardShouldPersistTaps="handled"
                contentContainerStyle={{
                  paddingVertical: 12,
                  paddingBottom: 35,
                }}
              >
                <Animated.View
                  key={page}
                  entering={reduce ? undefined : FadeIn.duration(230)}
                  style={{ gap: 15 }}
                >
                  {page !== "Home" && title(labels[page] || page, 31)}
                  {body()}
                </Animated.View>
              </ScrollView>
            )}
          </View>
          {!wide && !guard && navigation}
        </KeyboardAvoidingView>
        <EbookImportModal
          visible={importModalOpen}
          dark={dark}
          token={token}
          books={data.books}
          targetBook={importTargetBook}
          onClose={() => {
            setImportModalOpen(false);
            setImportTargetBook(undefined);
          }}
          onImported={async (bookId, shouldOpen) => {
            setImportModalOpen(false);
            setImportTargetBook(undefined);
            await reload();
            if (shouldOpen) {
              const items = await api<Attachment[]>(
                "/books/" + bookId + "/files",
                token,
              );
              const snap = await api<Snapshot>("/library", token);
              const unpacked = unpack(snap);
              const targetB = unpacked.books.find((x) => x.id === bookId);
              const ebook = items.find((f) => !audioFile(f));
              if (targetB && ebook) openHybridFile(targetB, ebook);
            }
          }}
        />
        <CompletionModal
          visible={!!completionBook}
          dark={dark}
          book={completionBook}
          initialPage={completionPage}
          initialTotalPages={completionTotal}
          onConfirmComplete={async (b, completedAt, nextStars, nextReview) => {
            await mutate(b, "status", {
              readingStatus: "COMPLETED",
              completedAt,
              stars: nextStars > 0 ? nextStars : undefined,
              review: nextReview || undefined,
            });
            await reload();
          }}
          onCreateIllustratedReview={(b) => {
            setCompletionBook(undefined);
            setReviewBook(b);
            setEditingReview(undefined);
            go("ReviewStudio");
          }}
          onClose={() => setCompletionBook(undefined)}
        />
      </SafeAreaView>
    </GestureHandlerRootView>
  );
}
