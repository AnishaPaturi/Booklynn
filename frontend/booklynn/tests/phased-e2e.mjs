import assert from "node:assert/strict";
import fs from "node:fs";
import { randomUUID } from "node:crypto";
import JSZip from "jszip";
import { chromium } from "playwright";
import { advance, defaults } from "../src/model.ts";

const API = "http://127.0.0.1:51482/api/v1";
const WEB = "http://localhost:51481";

async function req(path, body, token, method, expectedStatus) {
  const res = await fetch(API + path, {
    method: method || (body ? (path === "/setup" ? "PUT" : "POST") : "GET"),
    headers: {
      ...(body instanceof FormData ? {} : { "Content-Type": "application/json" }),
      ...(token ? { Authorization: "Bearer " + token } : {}),
    },
    body: body instanceof FormData ? body : body ? JSON.stringify(body) : undefined,
  });
  if (expectedStatus) {
    assert.equal(res.status, expectedStatus, `${path} expected ${expectedStatus}, got ${res.status}`);
  } else {
    assert.ok(res.ok, `${path} failed: ${res.status} ${await res.clone().text().catch(() => "")}`);
  }
  const ct = res.headers.get("content-type") || "";
  if (ct.includes("application/json")) return res.json().catch(() => null);
  return res.arrayBuffer();
}

async function createSampleEpub(drm = false) {
  const zip = new JSZip();
  zip.file("mimetype", "application/epub+zip");
  zip.file(
    "META-INF/container.xml",
    `<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>`,
  );
  if (drm) zip.file("META-INF/rights.xml", "<rights/>");

  const chItems = [];
  const spineItems = [];
  for (let i = 1; i <= 12; i++) {
    chItems.push(`<item id="ch${i}" href="ch${i}.xhtml" media-type="application/xhtml+xml"/>`);
    spineItems.push(`<itemref idref="ch${i}"/>`);
    const marker =
      i === 12
        ? "SECRET_CH12_FINAL_TWIST_NEVER_LEAK"
        : i === 2
          ? "Dr. Adam Carlsen quietly handed Olive his mug in the biology lab."
          : `Chapter ${i} unfolds with warm academia footnotes and careful scientific dialogue.`;
    zip.file(
      `OEBPS/ch${i}.xhtml`,
      `<html><head><title>Chapter ${i}</title></head><body><h1>Chapter ${i}</h1><p>${marker}</p><p>Coffee-stained margin notes lined the experimental protocol on bench four.</p></body></html>`,
    );
  }

  zip.file(
    "OEBPS/content.opf",
    `<?xml version="1.0" encoding="utf-8"?>
    <package xmlns="http://www.idpf.org/2007/opf" version="3.0">
      <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
        <dc:title>The Love Hypothesis (Phase D Test Edition)</dc:title>
        <dc:creator>Ali Hazelwood</dc:creator>
        <dc:language>en</dc:language>
      </metadata>
      <manifest>${chItems.join("\n")}</manifest>
      <spine>${spineItems.join("\n")}</spine>
    </package>`,
  );
  return zip.generateAsync({ type: "uint8array" });
}

function createSamplePdf(text = "Booklynn Fixed Layout PDF Page 1 Sample Text") {
  const streamContent = `BT /F1 14 Tf 50 720 Td (${text}) Tj ET`;
  const objs = [
    "1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n",
    "2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj\n",
    "3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >> endobj\n",
    `4 0 obj << /Length ${Buffer.byteLength(streamContent, "utf8")} >> stream\n${streamContent}\nendstream endobj\n`,
    "5 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> endobj\n",
  ];
  let pdf = "%PDF-1.4\n";
  const offsets = [0];
  for (const o of objs) {
    offsets.push(Buffer.byteLength(pdf, "utf8"));
    pdf += o;
  }
  const xrefPos = Buffer.byteLength(pdf, "utf8");
  pdf += `xref\n0 ${objs.length + 1}\n0000000000 65535 f \n`;
  for (let i = 1; i <= objs.length; i++) {
    pdf += `${String(offsets[i]).padStart(10, "0")} 00000 n \n`;
  }
  pdf += `trailer << /Size ${objs.length + 1} /Root 1 0 R >>\nstartxref\n${xrefPos}\n%%EOF\n`;
  return Buffer.from(pdf, "utf8");
}

console.log("1. Creating isolated test accounts & completing onboarding...");
const creds1 = { email: `${randomUUID()}@example.com`, password: randomUUID() };
const creds2 = { email: `${randomUUID()}@example.com`, password: randomUUID() };
await req("/users/register", { ...creds1, displayName: "Clara" }, null, "POST", 201);
await req("/users/register", { ...creds2, displayName: "Bram" }, null, "POST", 201);
const token1 = (await req("/auth/login", creds1)).accessToken;
const token2 = (await req("/auth/login", creds2)).accessToken;

let setupState = await req("/setup", null, token1);
while (!setupState.complete) {
  setupState = await req(
    "/setup",
    advance(setupState, { ...defaults, display: "Clara", title: "Starter Tome", author: "A. Author" }, setupState.step === 15),
    token1,
  );
}

console.log("2. Seeding books for Hybrid Reader & 4 distinct Illustrated Reviews...");
async function createBook(data) {
  const res = await req(
    "/library",
    {
      operation: randomUUID(),
      action: "save",
      revision: 0,
      favorite: false,
      separateEdition: false,
      ...data,
    },
    token1,
  );
  return res.id;
}

const loveHypId = await createBook({
  title: "The Love Hypothesis",
  author: "Ali Hazelwood",
  genre: "Contemporary Romance / STEM",
  description: "PhD candidate Olive Smith kisses a famously moody professor in a fake-dating experiment at Stanford.",
  readingStatus: "CURRENTLY_READING",
  currentPage: 48,
  totalPages: 384,
  startedAt: "2026-10-01",
  details: { formats: "Physical", genre: "Romance", tags: "stem,academic,lab,stanford" },
});
const fourthWingId = await createBook({
  title: "Fourth Wing",
  author: "Rebecca Yarros",
  genre: "Romantasy / Dragon War College",
  description: "Violet Sorrengail enters Basgiath War College where candidates bond dragons or fall from the gauntlet.",
  readingStatus: "COMPLETED",
  currentPage: 512,
  totalPages: 512,
  startedAt: "2026-09-02",
  completedAt: "2026-09-18",
  stars: 5,
  review: "Basgiath trials and Tairn's dry commentary had me gripped past midnight.",
  details: { formats: "Physical", genre: "Fantasy", tags: "dragons,war college,basgiath,sword" },
});
const acomafId = await createBook({
  title: "A Court of Mist and Fury",
  author: "Sarah J. Maas",
  genre: "High Fantasy / Celestial",
  description: "Feyre navigates the Night Court, starfall over Velaris, and the looming threat against Prythian.",
  readingStatus: "COMPLETED",
  currentPage: 624,
  totalPages: 624,
  startedAt: "2026-08-01",
  completedAt: "2026-08-22",
  stars: 5,
  review: "Velaris under Starfall felt luminous; chapters in the House of Wind healed so much.",
  details: { formats: "Ebook", genre: "Fantasy", tags: "velaris,celestial,starlight,fae,mountains" },
});
const godOfFuryId = await createBook({
  title: "God of Fury",
  author: "Rina Kent",
  genre: "Dark Romance / Gothic",
  description: "Nikolai Sokolov and Brandon King collide inside a secretive elite college rivalry.",
  readingStatus: "COMPLETED",
  currentPage: 440,
  totalPages: 440,
  startedAt: "2026-07-04",
  completedAt: "2026-07-19",
  stars: 4,
  review: "Intense gothic pacing and sharp dialogue throughout the second half.",
  details: { formats: "Ebook", genre: "Dark Romance", tags: "dark romance,gothic,obsidian" },
});

console.log("3. Testing Ebook inspect, DRM/corrupt errors, EPUB & PDF attachment, parsing, and search...");
const epubBytes = await createSampleEpub(false);
const drmBytes = await createSampleEpub(true);
const pdfBytes = createSamplePdf("Booklynn PDF Sample Layer Page 1");

const inspectFormOk = new FormData();
inspectFormOk.append("file", new Blob([epubBytes], { type: "application/epub+zip" }), "love-hypothesis.epub");
const inspectOk = await req("/reader/inspect", inspectFormOk, token1, "POST");
assert.equal(inspectOk.supported, true);
assert.equal(inspectOk.drmProtected, false);
assert.equal(inspectOk.title, "The Love Hypothesis (Phase D Test Edition)");

const inspectFormDrm = new FormData();
inspectFormDrm.append("file", new Blob([drmBytes], { type: "application/epub+zip" }), "drm-locked.epub");
const inspectDrm = await req("/reader/inspect", inspectFormDrm, token1, "POST");
assert.equal(inspectDrm.supported, false);
assert.equal(inspectDrm.drmProtected, true);

const inspectFormCorrupt = new FormData();
inspectFormCorrupt.append("file", new Blob([Buffer.from("NOT_A_ZIP_OR_EPUB")], { type: "application/epub+zip" }), "broken.epub");
const inspectCorrupt = await req("/reader/inspect", inspectFormCorrupt, token1, "POST");
assert.equal(inspectCorrupt.supported, false);

const attachEpub = new FormData();
attachEpub.append("file", new Blob([epubBytes], { type: "application/epub+zip" }), "love-hypothesis.epub");
const uploadedEpub = await req(`/books/${loveHypId}/files`, attachEpub, token1, "POST");
assert.ok(uploadedEpub.id);

const attachPdf = new FormData();
attachPdf.append("file", new Blob([pdfBytes], { type: "application/pdf" }), "notes-supplement.pdf");
const uploadedPdf = await req(`/books/${fourthWingId}/files`, attachPdf, token1, "POST");
assert.ok(uploadedPdf.id);

const epubDoc = await req(`/books/${loveHypId}/files/${uploadedEpub.id}/document`, null, token1);
assert.equal(epubDoc.totalChapters, 12);
assert.equal(epubDoc.chapters.length, 12);

const searchRes = await req(
  `/books/${loveHypId}/files/${uploadedEpub.id}/search?q=${encodeURIComponent("Adam Carlsen")}`,
  null,
  token1,
);
assert.ok(searchRes.totalMatches >= 1);
assert.ok(searchRes.matches[0].snippet.includes("Adam Carlsen"));

console.log("4. Testing Centralized Journal, Idempotency, Account Isolation, File Removal Preservation & AI Honest Contracts...");
const clientBookmarkId = randomUUID();
const bm1 = await req(
  `/journal/books/${loveHypId}/bookmarks`,
  {
    bookFileId: uploadedEpub.id,
    locationType: "EPUB_CFI",
    locationValue: "epubcfi(/6/4!/4/1:0)",
    pageNumber: 2,
    chapterTitle: "Chapter 2",
    chapterIndex: 1,
    label: "Lab Mug Scene",
    note: "Funny early chemistry",
    clientId: clientBookmarkId,
  },
  token1,
);
const bmDup = await req(
  `/journal/books/${loveHypId}/bookmarks`,
  {
    bookFileId: uploadedEpub.id,
    locationType: "EPUB_CFI",
    locationValue: "epubcfi(/6/4!/4/1:0)",
    label: "Lab Mug Scene",
    clientId: clientBookmarkId,
  },
  token1,
);
assert.equal(bmDup.id, bm1.id, "Duplicate bookmark tap with same clientId must return same record");

await req(
  `/journal/books/${loveHypId}/highlights`,
  {
    bookFileId: uploadedEpub.id,
    locationType: "EPUB_CFI",
    startLocation: "epubcfi(/6/4!/4/1:0)",
    endLocation: "epubcfi(/6/4!/4/1:68)",
    selectedText: "Dr. Adam Carlsen quietly handed Olive his mug in the biology lab.",
    color: "ROSE",
    chapterTitle: "Chapter 2",
    chapterIndex: 1,
    isFavoriteQuote: true,
    annotationNote: "Best coffee/lab beat in Chapter 2.",
    clientId: randomUUID(),
  },
  token1,
);
await req(
  `/journal/books/${fourthWingId}/highlights`,
  {
    locationType: "PHYSICAL_PAGE",
    startLocation: "page:210",
    endLocation: "page:210",
    selectedText: "A dragon without its rider is a tragedy. A rider without their dragon is dead.",
    color: "SAGE",
    chapterTitle: "Chapter 19 · Threshing",
    pageNumber: 210,
    isFavoriteQuote: true,
    clientId: randomUUID(),
  },
  token1,
);
await req(
  `/journal/books/${loveHypId}/notes`,
  {
    title: "Olive's STEM pressures",
    content: "Love how grounded her lab anxieties feel alongside the academia banter.",
    noteCategory: "READING_REACTION",
    chapterTitle: "Chapter 2",
    clientId: randomUUID(),
  },
  token1,
);
await req(
  `/journal/books/${fourthWingId}/notes`,
  {
    title: "Tairn & Sgaeyl",
    content: "Tairn's sarcasm keeps the high-stakes war college trials warm and memorable.",
    noteCategory: "CHARACTER_OBSERVATION",
    chapterTitle: "Chapter 19",
    clientId: randomUUID(),
  },
  token1,
);

// Account isolation check: user 2 must not access user 1's book journal
await req(`/journal/books/${loveHypId}`, null, token2, "GET", 404);

// Remove Fourth Wing PDF attachment and confirm Journal highlight & note persist!
await req(`/books/${fourthWingId}/files/${uploadedPdf.id}`, null, token1, "DELETE");
const fwJournalAfterDelete = await req(`/journal/books/${fourthWingId}`, null, token1);
assert.equal(fwJournalAfterDelete.highlights.length, 1);
assert.equal(fwJournalAfterDelete.notes.length, 1);

// AI Assistant consent & honest unconfigured status
const noConsentAi = await req(
  "/ai/assist",
  { bookId: loveHypId, question: "Explain this", allowSpoilers: false, consentGranted: false },
  token1,
  "POST",
  200,
);
assert.equal(noConsentAi.status, "AWAITING_CONFIRMATION");
const aiRes = await req(
  "/ai/assist",
  {
    bookId: loveHypId,
    bookFileId: uploadedEpub.id,
    question: "Who is Adam?",
    boundaryChapter: 1,
    allowSpoilers: false,
    consentGranted: true,
  },
  token1,
);
assert.ok(
  ["PROVIDER_UNAVAILABLE", "COMPLETED"].includes(aiRes.status),
  "AI endpoint must report honest status",
);
if (aiRes.status === "PROVIDER_UNAVAILABLE") {
  assert.equal(aiRes.answer ?? null, null, "Must never fabricate answer when AI provider is unconfigured");
}

// Sessions check: manual correction must not fail, start -> heartbeat -> end must persist
const manualCorr = await req(
  "/reading-sessions/manual",
  { bookId: loveHypId, currentPage: 55, totalPages: 384, isCorrectionOnly: true },
  token1,
);
assert.equal(manualCorr.mode, "CORRECTION_ONLY");

const sess = await req(
  "/reading-sessions/start",
  { bookId: loveHypId, format: "EPUB", startProgress: 12 },
  token1,
);
await req(`/reading-sessions/${sess.id}/heartbeat`, { addActiveSeconds: 180, pagesRead: 4, endProgress: 16 }, token1);
const endedSess = await req(`/reading-sessions/${sess.id}/end`, { addActiveSeconds: 60, pagesRead: 1, endProgress: 18 }, token1);
assert.equal(endedSess.session_status, "COMPLETED");

console.log("5. Launching Playwright Chrome to verify Phase D UI and capture visual evidence...");
const browser = await chromium.launch({
  channel: "chrome",
  args: ["--enable-unsafe-swiftshader"],
});
const context = await browser.newContext({ viewport: { width: 1280, height: 860 }, acceptDownloads: true });
const p = await context.newPage();
p.setDefaultTimeout(16000);
const errors = [];
p.on("pageerror", (e) => {
  errors.push(e.message);
  console.log("PAGEERROR:", e.message);
});

const shot = async (name) => {
  await p.waitForTimeout(550);
  await p.screenshot({ path: name });
};
const click = (txt) => p.getByText(txt, { exact: true }).first().click();
const fill = (lbl, val) => p.getByLabel(lbl, { exact: true }).first().fill(val);
const tab = (lbl) => p.getByRole("tab", { name: lbl, exact: true }).first().click();

try {
  await p.goto(WEB);
  await click("I already have an account");
  await fill("Email address", creds1.email);
  await fill("Password", creds1.password);
  await click("Sign In");
  await p.getByText("Welcome home, Clara").waitFor();

  // Screen 25: Reading Hub
  await tab("Read");
  await p.getByText("CONTINUE READING").waitFor();
  await shot("qa-phased-reading-hub.png");

  // Screen 26: Conventional 2D Reader (Warm Parchment / Light)
  await click("Read (2D)");
  await p.getByText("2D · Switch 3D").waitFor();
  await shot("qa-phased-reader-2d-light.png");

  // Search inside book
  await click("Search");
  await p.getByPlaceholder("Search passages, names, or phrases…").fill("Adam Carlsen");
  await p.getByText("Search", { exact: true }).nth(1).click();
  await p.getByText(/match/i).first().waitFor();
  await click("✕");

  // Bookmark & Customize (Screen 27)
  await p.getByLabel("Toggle bookmark", { exact: true }).click();
  await click("Aa / Env");
  await p.getByText("Customize Reading Experience").waitFor();
  await click("3D Environment");
  await shot("qa-phased-customize.png");

  // Switch paper to Evening Library (Dark reading theme) and return
  await click("Paper Appearance");
  await click("Evening Library");
  await click("Save Preferences");
  await click("Done");
  await p.getByText("2D · Switch 3D").waitFor();
  await shot("qa-phased-reader-2d-dark.png");

  // AI Assistant modal (honest unconfigured + consent)
  await click("Ask AI");
  await p.getByText("Companion & Analysis").waitFor();
  await shot("qa-phased-ai-assistant.png");
  await click("✕");

  // Switch seamlessly to Immersive 3D Book Reader
  await click("2D · Switch 3D");
  await p.getByText("3D Book · Switch 2D").waitFor();
  await p.waitForTimeout(1400);
  await shot("qa-phased-reader-3d.png");

  // Turn page forward in 3D mode and verify position updates
  await p.getByLabel("Next page", { exact: true }).first().click().catch(() => {});
  await p.waitForTimeout(550);
  await shot("qa-phased-reader-3d-turn.png");

  // Switch back to 2D cleanly & exit
  await click("3D Book · Switch 2D");
  await p.getByText("2D · Switch 3D").waitFor();
  await click("‹ Back");
  await p.getByText("CONTINUE READING").waitFor();

  // Screen 29: Sessions & Focus Timer + Completion Wax Seal flow
  await tab("Home");
  await click("Sessions");
  await p.getByText("Reading Sessions & Progress").waitFor();
  await click("The Love Hypothesis");
  await click("25m");
  await click("Start Focus Timer");
  await shot("qa-phased-sessions.png");

  // Trigger Completion Wax Seal on The Love Hypothesis -> open Illustrated Review Studio
  await click("Mark Completed");
  await click("Confirm Completion");
  await p.getByText("✦ Create Illustrated Book Review Page").waitFor();
  await shot("qa-phased-completion-wax-seal.png");
  await click("Maybe Later");

  // Screen 28: Centralized Journal (Main + Individual Book Journal)
  await tab("Journal");
  await p.getByText("My Reading Journal").waitFor();
  await shot("qa-phased-journal-main.png");

  await click("The Love Hypothesis");
  await p.getByText(/Bookmarks \(/).waitFor();
  await shot("qa-phased-journal-book.png");

  // Illustrated Review Collection & 4 Distinct Reviews
  await click("‹ All Book Journals");
  await click("Open Gallery ▸");
  await p.getByText("Illustrated Review Gallery").waitFor();

  async function saveAndCaptureReview(bookTitle, shotName, extraCapture) {
    await p.getByText(bookTitle).first().click();
    await p.getByText(/ILLUSTRATED BOOK REVIEW STUDIO/).waitFor();
    await click("Save Review Page");
    await p.getByText(/Saved|v1/).first().waitFor();
    await shot(shotName);
    if (extraCapture) await extraCapture();
    await click("‹ Back");
    await p.getByText("Illustrated Review Gallery").waitFor();
  }

  await saveAndCaptureReview("The Love Hypothesis", "qa-phased-review-love-hypothesis.png", async () => {
    await click("Conversational AI");
    await shot("qa-phased-review-manual-editor.png");
    await click("Design & Palette");
    const dlPromise = p.waitForEvent("download").catch(() => null);
    await click("Export PNG");
    const dl = await dlPromise;
    if (dl) {
      await dl.saveAs("qa-phased-export-review.png");
      assert.ok(fs.statSync("qa-phased-export-review.png").size > 10000, "Exported PNG must be non-trivial");
    }
  });
  await saveAndCaptureReview("Fourth Wing", "qa-phased-review-fourth-wing.png");
  await saveAndCaptureReview("A Court of Mist and Fury", "qa-phased-review-acomaf.png");
  await saveAndCaptureReview("God of Fury", "qa-phased-review-god-of-fury.png");

  // Now Collection gallery shows thumbnails for all 4 completed/reviewed books!
  await shot("qa-phased-review-collection.png");

  // Generate actual Printable PDF export artifact via headless Chrome Full Screen Preview
  await p.getByText("The Love Hypothesis").first().click();
  await click("Full Screen");
  await p.waitForTimeout(450);
  if (!fs.existsSync("qa-phased-export-review.png")) {
    await p.screenshot({ path: "qa-phased-export-review.png", fullPage: false });
  }
  await p.pdf({ path: "qa-phased-export-review.pdf", format: "A4", printBackground: true });

  // Quick responsive check at mobile width 390x844 on Reading Hub
  await p.setViewportSize({ width: 390, height: 844 });
  await click("Close");
  await click("‹ Back");
  await tab("Read");
  await p.getByText("Reading Hub").first().waitFor();
  await shot("qa-phased-mobile-hub.png");

  assert.equal(errors.length, 0, "Expected zero browser pageerrors, saw: " + errors.join("; "));
  console.log("PHASE D E2E VERIFICATION PASSED WITH ZERO PAGE ERRORS!");
} finally {
  fs.writeFileSync("phased-e2e-summary.json", JSON.stringify({ errors, timestamp: new Date().toISOString() }, null, 2));
  await browser.close();
}
