export const statuses = {
  TO_READ: "Want to read",
  CURRENTLY_READING: "Currently reading",
  COMPLETED: "Completed",
  DNF: "Did not finish",
  DELETED: "Trash",
};
export type Status = keyof typeof statuses;
export type Details = {
  formats: string;
  edition?: string;
  genre?: string;
  tags?: string;
  seriesNumber?: string;
  cover?: string;
  seconds?: string;
  chapter?: string;
  location?: string;
};
export type Book = {
  id: string;
  title: string;
  author: string;
  description: string;
  series: string;
  publicationDate: string;
  language: string;
  publisher: string;
  isbn: string;
  readingStatus: Status;
  currentPage: number;
  totalPages: number;
  startedAt: string;
  completedAt: string;
  audioDurationSeconds: number;
  createdAt: string;
  hasCover?: boolean;
  spine?: string;
  back?: string;
  coverUpdatedAt?: string;
  revision: number;
  favorite: boolean;
  stars: number;
  review: string;
  reason: string;
  details: Details;
};
export type Shelf = { id: string; name: string; bookIds: string[] };
export type Day = {
  day: string;
  pages_read: number;
  epub_locations: number;
  chapters_listened: number;
  listening_seconds: number;
  reading_seconds: number;
};
export type Data = {
  books: Book[];
  deleted: Book[];
  shelves: Shelf[];
  activity: Day[];
  hidden: string[];
  alerts: { id: string; title: string; body: string; is_read: boolean }[];
};
type Copy = Pick<
  Book,
  "id" | "revision" | "favorite" | "stars" | "review" | "reason"
> & { details: string };
export function unpack(data: Data & { copies: Copy[] }): Data {
  const map = new Map(data.copies.map((v) => [v.id, v]));
  function enrich(b: Book): Book {
    const x = map.get(b.id);
    return {
      ...b,
      ...x,
      author:
        b.author ||
        (/^By /.test(b.description || "")
          ? b.description.slice(3)
          : "Unknown Author"),
      details: x?.details
        ? JSON.parse(x.details)
        : { formats: b.audioDurationSeconds ? "Audiobook" : "Physical" },
      revision: x?.revision || 0,
      favorite: !!x?.favorite,
    };
  }
  return {
    ...data,
    books: data.books.map(enrich),
    deleted: data.deleted.map(enrich),
  };
}
export const fields = [
  "title",
  "author",
  "isbn",
  "edition",
  "publisher",
  "publicationDate",
  "language",
  "genre",
  "series",
  "seriesNumber",
  "description",
  "tags",
  "currentPage",
  "totalPages",
  "startedAt",
  "completedAt",
  "seconds",
  "audioDurationSeconds",
  "chapter",
  "location",
  "reason",
];
export type Draft = Record<string, string>;
export function edit(b: Book): Draft {
  const raw = { ...b, ...b.details };
  return Object.fromEntries(
    [...fields, "formats", "readingStatus", "cover"].map((k) => [
      k,
      String(raw[k as keyof typeof raw] ?? ""),
    ]),
  );
}
export const blank = () =>
  ({ formats: "Physical", readingStatus: "TO_READ" }) as Draft;
export const clean = (v = "") => (v || "").toLowerCase().trim();
export const isbn = (v = "") =>
  String(v || "")
    .replace(/[\s-]/g, "")
    .toUpperCase();
export function validIsbn(v: string) {
  const s = isbn(v);
  if (/^97[89]\d{10}$/.test(s))
    return (
      [...s].reduce((n, d, i) => n + Number(d) * (i % 2 ? 3 : 1), 0) % 10 === 0
    );
  return (
    /^\d{9}[\dX]$/.test(s) &&
    [...s].reduce((n, d, i) => n + (d === "X" ? 10 : Number(d)) * (10 - i), 0) %
      11 ===
      0
  );
}
export function payload(d: Draft) {
  const title = d.title?.trim(),
    author = d.author?.trim();
  if (!title || !author || !d.formats)
    throw Error("Enter a title, author and format.");
  if (d.isbn && !validIsbn(d.isbn))
    throw Error("Check the ISBN and its check digit.");
  function number(k: string, min = 0) {
    if (!d[k]) return null;
    if (!/^\d{1,9}$/.test(d[k]) || Number(d[k]) < min)
      throw Error("Check the number for " + k + ".");
    return Number(d[k]);
  }
  const currentPage = number("currentPage") ?? 0,
    totalPages = number("totalPages", 1),
    audioDurationSeconds = number("audioDurationSeconds", 1),
    seconds = number("seconds");
  if (totalPages && currentPage > totalPages)
    throw Error("Current page exceeds total pages.");
  if (seconds && audioDurationSeconds && seconds > audioDurationSeconds)
    throw Error("Position exceeds duration.");
  for (const date of [d.startedAt, d.completedAt, d.publicationDate])
    if (
      date &&
      (!/^\d{4}-\d{2}-\d{2}$/.test(date) ||
        isNaN(Date.parse(date)) ||
        new Date(date).toISOString().slice(0, 10) !== date)
    )
      throw Error("Enter a valid date as YYYY-MM-DD.");
  if (d.startedAt && d.completedAt && d.completedAt < d.startedAt)
    throw Error("Completion must follow the start date.");
  if (
    !Object.hasOwn(statuses, d.readingStatus) ||
    d.readingStatus === "DELETED"
  )
    throw Error("Select a reading status.");
  if (d.seriesNumber && !/^\d+(\.\d+)?$/.test(d.seriesNumber))
    throw Error("Check the series number.");
  return {
    title,
    author,
    isbn: isbn(d.isbn) || null,
    language: d.language || null,
    publisher: d.publisher || null,
    publicationDate: d.publicationDate || null,
    description: d.description || null,
    series: d.series || null,
    currentPage,
    totalPages,
    startedAt: d.startedAt || null,
    completedAt: d.readingStatus === "COMPLETED" ? d.completedAt || null : null,
    readingStatus: d.readingStatus,
    reason: d.reason || "",
    audioDurationSeconds,
    shelf: d.shelf || null,
    details: {
      formats: d.formats,
      genre: d.genre || "",
      tags: d.tags || "",
      seriesNumber: d.seriesNumber || "",
      chapter: d.chapter || "",
      location: d.location || "",
      seconds: d.seconds || "",
      edition: d.edition || "",
      cover: d.cover || "",
    },
  };
}
export function duplicate(books: Book[], d: Draft) {
  return books.find(
    (b) =>
      (isbn(d.isbn) && isbn(d.isbn) === isbn(b.isbn)) ||
      (d.edition?.startsWith("/books/") && d.edition === b.details.edition) ||
      (clean(d.title) === clean(b.title) &&
        clean(d.author) === clean(b.author)),
  );
}
export const progress = (b: Book) =>
  b.readingStatus === "COMPLETED"
    ? 100
    : Math.min(
        100,
        Math.round(
          100 *
            (b.audioDurationSeconds && b.details.seconds
              ? +b.details.seconds / b.audioDurationSeconds
              : b.totalPages
                ? (b.currentPage || 0) / b.totalPages
                : 0),
        ),
      );
export const sorts = [
  "Newest",
  "Title A–Z",
  "Title Z–A",
  "Author",
  "Progress",
  "Completion date",
  "Publication date",
  "Rating",
  "Series order",
];
export function select(
  books: Book[],
  query: string,
  filter: string,
  sort: string,
) {
  const words = clean(query).split(/\s+/);
  return books
    .filter((b) => {
      if (
        filter &&
        filter !== "All" &&
        filter !== b.readingStatus &&
        !(filter === "Favourites" && b.favorite) &&
        !b.details.formats.split("|").includes(filter)
      )
        return false;
      const hay = clean(
        [
          b.title,
          b.author,
          b.isbn,
          b.series,
          b.language,
          b.publicationDate,
          b.details.genre,
          b.details.tags,
          b.details.edition,
        ].join(" "),
      );
      return (
        words.every((w) => hay.includes(w)) ||
        (!!isbn(query) && isbn(b.isbn).includes(isbn(query)))
      );
    })
    .sort((a, b) => {
      switch (sort) {
        case sorts[1]:
          return a.title.localeCompare(b.title);
        case sorts[2]:
          return b.title.localeCompare(a.title);
        case sorts[3]:
          return a.author.localeCompare(b.author);
        case sorts[4]:
          return progress(b) - progress(a);
        case sorts[5]:
          return (b.completedAt || "").localeCompare(a.completedAt || "");
        case sorts[6]:
          return (b.publicationDate || "").localeCompare(
            a.publicationDate || "",
          );
        case sorts[7]:
          return (b.stars || 0) - (a.stars || 0);
        case sorts[8]:
          return (
            (a.series || "").localeCompare(b.series || "") ||
            Number(a.details.seriesNumber || 0) -
              Number(b.details.seriesNumber || 0)
          );
        default:
          return b.createdAt.localeCompare(a.createdAt);
      }
    });
}
export function dateKey(date = new Date()) {
  return new Date(date.getTime() - date.getTimezoneOffset() * 60000)
    .toISOString()
    .slice(0, 10);
}
export function streak(days: Day[], now = new Date()) {
  const set = new Set(days.map((x) => x.day)),
    date = new Date(now);
  if (!set.has(dateKey(date))) date.setDate(date.getDate() - 1);
  let n = 0;
  while (set.has(dateKey(date))) {
    n++;
    date.setDate(date.getDate() - 1);
  }
  return n;
}
export function duration(n: number) {
  return [Math.floor(n / 3600), Math.floor((n % 3600) / 60), Math.floor(n % 60)]
    .map((v) => String(v).padStart(2, "0"))
    .join(":");
}
