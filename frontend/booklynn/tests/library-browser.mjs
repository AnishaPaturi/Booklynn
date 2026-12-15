import fs from "node:fs";
import { chromium } from "playwright";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { advance, defaults } from "../src/model.ts";
const credentials = {
  email: randomUUID() + "@example.com",
  password: randomUUID(),
};
const url = "http://127.0.0.1:51482/api/v1";
async function request(path, body, token) {
  const res = await fetch(url + path, {
    method: body ? (path === "/setup" ? "PUT" : "POST") : "GET",
    headers: {
      "Content-Type": "application/json",
      ...(token ? { Authorization: "Bearer " + token } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  assert.ok(res.ok, path + " " + res.status);
  return res.json();
}
await request("/users/register", { ...credentials, displayName: "June" });
const { accessToken } = await request("/auth/login", credentials);
let s = await request("/setup", undefined, accessToken);
while (!s.complete)
  s = await request(
    "/setup",
    advance(s, { ...defaults, display: "June" }, s.step === 15),
    accessToken,
  );
const browser = await chromium.launch({
  channel: "chrome",
  args: ["--enable-unsafe-swiftshader"],
});
const page = await browser.newPage({ viewport: { width: 390, height: 844 } });
page.setDefaultTimeout(13000);
const errors = [];
page.on("pageerror", (e) => {
  errors.push(e.message);
  console.log(e.message.slice(0, 140));
});
page.on("response", (r) => {
  if (r.status() >= 400) console.log(r.status(), r.url().split("?")[0]);
});
const click = (label) => page.getByText(label, { exact: true }).first().click();
const wait = (label) =>
  page.getByText(label, { exact: true }).first().waitFor();
const fill = (label, value) =>
  page.getByLabel(label, { exact: true }).first().fill(value);
const tab = (label) =>
  page.getByRole("tab", { name: label, exact: true }).click();
const shot = async (name) => {
  await page.waitForTimeout(450);
  await page.screenshot({ path: "qa-" + name + ".png" });
};
try {
  await page.goto("http://localhost:51481");
  await click("I already have an account");
  await fill("Email address", credentials.email);
  await fill("Password", credentials.password);
  await click("Sign In");
  await wait("Welcome home, June");
  await click("Add a book");
  await click("Add manually");
  await fill("Title", "Middlemarch");
  await fill("Author", "George Eliot");
  await fill("Page count", "520");
  await click("Currently reading");
  await fill("Current page", "19");
  await click("Preview book");
  await click("Add to library");
  await wait("Book details");
  await click("Spine");
  await shot("details");
  await click("♡ Favourite");
  await wait("♥ Favourited");
  await click("Rate & review");
  await click("4 ★");
  await fill("Your review", "Keep for rereading");
  await click("Save review");
  await wait("Book details");
  await click("Did not finish");
  await fill("DNF reason", "Taking a break");
  await click("Preview book");
  await click("Save changes");
  await wait("Taking a break");
  await tab("Home");
  await wait("Welcome home, June");
  await shot("home");
  await tab("Shelves");
  await fill("New shelf name", "Classics");
  await click("Create shelf");
  await click("Open shelf");
  await wait("No books match this view.");
  await tab("Library");
  await click("Covers");
  await click("Spines");
  await click("List");
  await click("Favourites");
  await click("George Eliot");
  await click("Add to Classics");
  await wait("Remove from Classics");
  await click("Reading history");
  await wait("Reading history");
  await click("‹ Back");
  await click("Remove from library");
  await click("Keep in library");
  await click("Remove from library");
  await click("Move to Trash");
  await click("Undo");
  await wait("George Eliot");
  await page.setViewportSize({ width: 1100, height: 830 });
  await shot("desktop");
  await click("Search");
  await fill("Title, author, ISBN, genre, series or tag", "Middlemarch");
  await wait("George Eliot");
  await tab("Profile");
  await wait("June");
  const remote = await request("/library", undefined, accessToken);
  assert.equal(remote.books.length, 1);
  assert.equal(remote.books[0].readingStatus, "DNF");
  assert.equal(remote.books[0].currentPage, 19);
  assert.equal(remote.copies[0].stars, 4);
  assert.ok(remote.copies[0].favorite);
  await tab("Library");
  await click("George Eliot");
  await click("Manage files");
  async function upload(label, name, mimeType, buffer) {
    const waiting = page.waitForEvent("filechooser");
    await click(label);
    await (await waiting).setFiles({ name, mimeType, buffer });
  }
  await upload(
    "Attach file",
    "chapter.txt",
    "text/plain",
    Buffer.from("A letter waited on the shelf."),
  );
  await click("Read text");
  await page
    .getByText(/A letter waited on the shelf/)
    .first()
    .waitFor();
  await click("Save position");
  await wait("Position saved");
  await click("‹ Back");
  await upload(
    "Upload back artwork",
    "art.png",
    "image/png",
    fs.readFileSync("public/512.png"),
  );
  await click("Save back crop");
  await wait("Replace back artwork");
  await click("‹ Back");
  await click("Back");
  await tab("Home");
  await click("Add a book");
  await upload(
    "Import collection · CSV",
    "books.csv",
    "text/csv",
    Buffer.from(
      "Title,Author\\nNorthanger Abbey,Jane Austen\\nMiddlemarch,George Eliot\\nMissing author,\\n".replaceAll(
        "\\n",
        "\n",
      ),
    ),
  );
  await wait("Import 1 books");
  await click("Import 1 books");
  await page
    .getByText(/1 added/)
    .first()
    .waitFor();
  await tab("Library");
  await wait("Northanger Abbey");
  await tab("Discover");
  await click("Fantasy");
  await page
    .getByText(/Review edition/)
    .first()
    .waitFor();
  await click("Review edition");
  await wait("Preview book");
  console.log(
    "Artwork, CSV preview, duplicate filtering, import and catalogue selection passed",
  );
  assert.deepEqual(errors, []);
  console.log(
    "Phase B web passed: mobile add, preview, favourite, review, DNF, shelves, history, trash, undo, desktop search, profile and second session",
  );
} catch (e) {
  console.log((await page.locator("body").innerText()).slice(0, 650));
  await shot("error");
  throw e;
} finally {
  await browser.close();
}
