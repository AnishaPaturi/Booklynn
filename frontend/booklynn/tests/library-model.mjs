import assert from "node:assert/strict";
import test from "node:test";
import {
  validIsbn,
  select,
  progress,
  duplicate,
  blank,
  payload,
  streak,
  unpack,
} from "../src/library/model.ts";
const d = {
  ...blank(),
  title: "Emma",
  author: "Austen",
  isbn: "9780141439587",
  formats: "Physical|Ebook",
  totalPages: "400",
  currentPage: "75",
  readingStatus: "CURRENTLY_READING",
};
test("ISBN10, ISBN13, checksum", () => {
  assert.ok(validIsbn("0-306-40615-2"));
  assert.ok(validIsbn("978-0-306-40615-7"));
  assert.ok(!validIsbn("9780306406158"));
  assert.ok(!validIsbn("100"));
});
test("dates, pages and audio validation", () => {
  for (const invalid of [
    { author: "" },
    { formats: "" },
    { currentPage: "401" },
    { startedAt: "2024-02-31" },
    { seconds: "20", audioDurationSeconds: "10" },
    { totalPages: "1.5" },
    { startedAt: "2025-02-01", completedAt: "2024-01-01" },
  ])
    assert.throws(() => payload({ ...d, ...invalid }));
});
test("edition duplicate and status treatment", () => {
  const b = payload(d);
  assert.ok(duplicate([b], d));
  assert.equal(progress(b), 19);
  assert.equal(progress({ ...b, readingStatus: "COMPLETED" }), 100);
});
test("backward-compatible Phase A book", () => {
  const row = unpack({
    books: [{ id: "1", title: "Test", description: "By Writer" }],
    copies: [],
    deleted: [],
  }).books[0];
  assert.equal(row.author, "Writer");
  assert.equal(row.revision, 0);
});
test("streak respects calendar boundaries", () =>
  assert.equal(
    streak(
      [{ day: "2025-01-01" }, { day: "2024-12-31" }],
      new Date(2025, 0, 2),
    ),
    2,
  ));
test("filter 10,000 books and sort without modifying input", () => {
  const base = payload(d);
  const books = Array.from({ length: 10000 }, (_, i) => ({
    ...base,
    id: i,
    title: "Volume " + i,
    favorite: i % 2 === 0,
    createdAt: String(i),
  }));
  const begin = performance.now();
  assert.equal(select(books, "Austen", "Favourites", "Title Z–A").length, 5000);
  assert.equal(
    select(books, "978-0141439587", "Ebook", "Progress").length,
    10000,
  );
  assert.equal(books[0].id, 0);
  console.log(
    "10k filter + sort, two passes (ms)",
    Math.round(performance.now() - begin),
  );
});
