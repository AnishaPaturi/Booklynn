import assert from "node:assert/strict";
import { advance, defaults } from "../src/model.ts";
const base = "http://127.0.0.1:51482/api/v1";
async function call(path, body, token, status = 200) {
  const res = await fetch(base + path, {
    method: body ? (path === "/setup" ? "PUT" : "POST") : "GET",
    headers: {
      "Content-Type": "application/json",
      ...(token ? { Authorization: "Bearer " + token } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  assert.equal(res.status, status, path + " " + res.status);
  return res.json().catch(() => null);
}
async function account() {
  const credentials = {
    email: crypto.randomUUID() + "@example.com",
    password: crypto.randomUUID(),
  };
  await call(
    "/users/register",
    { ...credentials, displayName: "Test" },
    null,
    201,
  );
  const login = async () =>
    (await call("/auth/login", credentials)).accessToken;
  return { credentials, login, token: await login() };
}
await call("/setup", null, null, 401);
const one = await account(),
  two = await account(),
  other = await one.login();
const change = (data, status = 200, t = one.token) =>
  call(
    "/library",
    {
      revision: 0,
      favorite: false,
      separateEdition: false,
      operation: crypto.randomUUID(),
      ...data,
    },
    t,
    status,
  );
const read = () => call("/library", null, other);
const data = {
  operation: crypto.randomUUID(),
  action: "save",
  title: "Middlemarch",
  author: "George Eliot",
  readingStatus: "CURRENTLY_READING",
  currentPage: 10,
  totalPages: 500,
  details: { formats: "Ebook|Physical", genre: "Classic" },
};
await call("/library", null, null, 401);
const { id } = await change(data);
assert.equal((await change(data)).id, id);
await change({ ...data, operation: crypto.randomUUID() }, 409);
await change(
  { id, action: "favorite", revision: 1, favorite: true },
  404,
  two.token,
);
await change({ id, action: "favorite", revision: 1, favorite: true });
await change({ id, action: "favorite", revision: 1, favorite: false }, 409);
let snapshot = await read();
assert.equal(snapshot.books.length, 1);
assert.equal(snapshot.books[0].author, "George Eliot");
assert.equal(snapshot.copies[0].favorite, true);
await change({
  id,
  action: "status",
  revision: 2,
  readingStatus: "DNF",
  reason: "Later",
});
snapshot = await read();
assert.equal(snapshot.books[0].currentPage, 10);
assert.equal(snapshot.copies[0].reason, "Later");
await change({ id, action: "review", revision: 3, stars: 4, review: "Test" });
assert.equal((await read()).copies[0].stars, 4);
const shelf = await call("/shelves", { name: "Winter" }, one.token, 201);
await change({ id, action: "shelf", shelf: shelf.id, revision: 4 });
assert.ok((await read()).shelves[0].bookIds.includes(id));
await change({ id, action: "trash", revision: 5 });
assert.equal((await read()).deleted[0].id, id);
await change({ id, action: "restore", revision: 6 });
assert.equal((await read()).books[0].readingStatus, "DNF");
assert.equal((await call("/library", null, two.token)).books.length, 0);
console.log(
  "Library API passed: idempotent create, conflict, ownership, favorites, DNF, review, shelf, deletion and restore",
);
await change({
  id,
  action: "review",
  revision: 7,
  stars: 4.5,
  review: "Reread",
});
assert.equal((await read()).copies[0].stars, 4.5);
await change({
  id,
  action: "status",
  revision: 8,
  readingStatus: "CURRENTLY_READING",
  restart: true,
});
assert.equal((await read()).books[0].currentPage, 0);
const cycles = await call("/library/" + id + "/cycles", null, other);
assert.equal(cycles[0].page_number, 10);
assert.equal(cycles[0].stars, 4.5);
assert.equal(
  (await call("/library/" + id + "/cycles", null, two.token)).length,
  0,
);
await change({ id, action: "status", revision: 9, readingStatus: "COMPLETED" });
await change({
  id,
  action: "status",
  revision: 10,
  readingStatus: "CURRENTLY_READING",
  restart: true,
});
assert.equal((await call("/library/" + id + "/cycles", null, other)).length, 2);
await change({ id, action: "removeReview", revision: 11 });
assert.equal((await read()).copies[0].stars, null);
await call("/library/layout", { x: 10, y: 90, mode: "Covers" }, one.token);
assert.equal((await read()).layout[0].widget_y, 90);
await call(
  "/library/feedback",
  { edition: "/books/example", hide: true },
  one.token,
);
assert.deepEqual((await read()).hidden, ["/books/example"]);
console.log(
  "Half stars, restart, reread, archived review, owner isolation, layout and feedback passed",
);
import fs from "node:fs";
const art = new Blob([fs.readFileSync("public/512.png")], {
  type: "image/png",
});
const media = async (path, blob, name, expected = 200, token = one.token) => {
  const form = new FormData();
  if (blob) form.append("file", blob, name);
  const r = await fetch(base + path, {
    method: blob ? "POST" : "GET",
    headers: { Authorization: "Bearer " + token },
    body: blob ? form : undefined,
  });
  assert.equal(r.status, expected, path + " " + r.status);
  return r;
};
const jacket = "/library/" + id + "/jacket/";
await media(jacket + "spine", art, "test.png", 422);
const uploaded = await (
  await media(jacket + "spine?left=42&right=58", art, "test.png")
).json();
assert.equal(uploaded.digest, (await read()).copies[0].spine);
await media(jacket + "spine", null, null, 404, two.token);
const bytes = await (await media(jacket + "spine?rgba=true")).arrayBuffer();
const pixels = new DataView(bytes);
assert.equal(pixels.getInt32(4), 512);
assert.equal(bytes.byteLength, 8 + 4 * 512 * pixels.getInt32(0));
await media(jacket + "back", art, "back.png");
assert.ok((await read()).copies[0].back);
await media("/library/inspect", new Blob(["invalid"]), "bad.pdf", 422);
await media("/library/inspect", new Blob(["invalid"]), "bad.epub", 422);
const attached = await (
  await media(
    "/books/" + id + "/files",
    new Blob(["local reading test"]),
    "test.txt",
    201,
  )
).json();
assert.equal(
  (await call("/books/" + id + "/files", null, other))[0].id,
  attached.id,
);
console.log(
  "Artwork crop, normalization, access control, corrupt PDF/EPUB rejection and file attachment passed",
);
