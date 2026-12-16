import { chromium } from "playwright";
import { spawn } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import assert from "node:assert/strict";

const ROOT = process.cwd();
const SHOT_DIR = path.join(ROOT, "qa-screenshots");
fs.mkdirSync(SHOT_DIR, { recursive: true });

function wait(ms) {
  return new Promise((r) => setTimeout(r, ms));
}

async function waitForHttp(url, timeoutMs = 15000) {
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    try {
      const res = await fetch(url);
      if (res.ok) return true;
    } catch {
      // retry
    }
    await wait(300);
  }
  throw new Error(`Timed out waiting for ${url}`);
}

const serverProc = spawn(process.execPath, [path.join(ROOT, "node_modules/tsx/dist/cli.mjs"), "server/index.ts"], {
  cwd: ROOT,
  stdio: "pipe",
});
const previewProc = spawn(
  process.execPath,
  [path.join(ROOT, "node_modules/vite/bin/vite.js"), "preview", "--port", "51491", "--host", "127.0.0.1"],
  { cwd: ROOT, stdio: "pipe" }
);

try {
  await waitForHttp("http://127.0.0.1:51490/api/health");
  await waitForHttp("http://127.0.0.1:51491/");

  const browser = await chromium.launch({
    executablePath: "C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe",
    headless: true,
    args: ["--use-gl=angle", "--use-angle=swiftshader", "--enable-webgl"],
  });

  const context = await browser.newContext({ viewport: { width: 1366, height: 860 } });
  const page = await context.newPage();

  const consoleErrors = [];
  page.on("pageerror", (err) => consoleErrors.push(err.message));

  // 1. Splash -> Landing -> Sample Home
  await page.goto("http://127.0.0.1:51491/", { waitUntil: "networkidle" });
  await page.waitForSelector("text=Welcome to Booklynn", { timeout: 10000 });
  await page.waitForTimeout(500);
  await page.screenshot({ path: path.join(SHOT_DIR, "01-landing.png") });

  await page.getByRole("button", { name: /Explore Sample Sanctuary/i }).click();
  await page.waitForSelector("text=Combined Activity Today", { timeout: 10000 });
  await page.waitForTimeout(600);
  await page.screenshot({ path: path.join(SHOT_DIR, "02-home-sanctuary.png") });

  // 2. Check All 71 Screens Directory & visit key mandatory screens
  await page.getByRole("button", { name: /All 71 Screens Directory/i }).click();
  await page.waitForTimeout(300);
  const directoryCount = await page.locator("div[role='dialog'] button.clay-recessed").count();
  assert.equal(directoryCount, 71, `Expected 71 screens in directory, got ${directoryCount}`);

  // Screen 18: Individual 3D Bookshelf + Colour Sort
  await page.locator("div[role='dialog'] button.clay-recessed", { hasText: "#18" }).click();
  await page.waitForTimeout(700);
  await page.getByRole("button", { name: "Sort", exact: true }).click();
  await page.waitForTimeout(500);
  await page.screenshot({ path: path.join(SHOT_DIR, "03-bookshelf-3d-sorted.png") });

  // Screen 19: Decorations & Figurine Studio (Shelf-edge sitting)
  await page.getByRole("button", { name: "Decorate & Figurines" }).click();
  await page.waitForTimeout(700);
  await page.screenshot({ path: path.join(SHOT_DIR, "04-figurine-studio.png") });

  // Screen 64 & 65: Folder Scanner Sample Tree -> Grouped Audiobook Import
  await page.getByRole("button", { name: /Folder Scanner/i }).click();
  await page.waitForTimeout(400);
  await page.getByRole("button", { name: /Run Sample Folder Tree Demo/i }).click();
  await page.waitForTimeout(500);
  await page.screenshot({ path: path.join(SHOT_DIR, "05-scan-results.png") });

  // Screen 66 & 68: Live Voice Recorder & Non-Destructive AI Studio
  await page.getByRole("button", { name: /Voice Recorder/i }).click();
  await page.waitForTimeout(400);
  const editor = page.locator("textarea.clay-input");
  await editor.fill("I loved the parapet chapter, um it changed everything.");
  await page.getByRole("button", { name: "Save", exact: true }).click();
  await page.waitForTimeout(400);
  await page.screenshot({ path: path.join(SHOT_DIR, "06-voice-recorder.png") });

  await page.getByRole("button", { name: "AI Audio Studio" }).click();
  await page.waitForTimeout(400);
  await page.getByRole("button", { name: "Remove Filler Words" }).click();
  await page.waitForTimeout(300);
  await page.screenshot({ path: path.join(SHOT_DIR, "07-ai-audio-studio.png") });

  // Screen 28: Unified Journal & Illustrated Review Studio
  await page.getByRole("button", { name: /Journal & Reviews/i }).click();
  await page.waitForTimeout(400);
  await page.getByRole("button", { name: /Create My Illustrated Review/i }).click();
  await page.waitForTimeout(500);
  await page.screenshot({ path: path.join(SHOT_DIR, "08-illustrated-review.png") });

  // Screen 61: Central Booklynn AI
  await page.getByRole("button", { name: /Booklynn AI/i }).click();
  await page.waitForTimeout(400);
  await page.getByRole("button", { name: /Sort my fantasy shelf by colour/i }).click();
  await page.getByRole("button", { name: "Send", exact: true }).click();
  await page.waitForTimeout(500);
  await page.screenshot({ path: path.join(SHOT_DIR, "09-booklynn-ai.png") });

  assert.equal(consoleErrors.length, 0, `Uncaught page errors: ${consoleErrors.join("; ")}`);
  console.log("Playwright E2E passed cleanly with 9 screenshots captured in qa-screenshots/.");
  await browser.close();
} finally {
  serverProc.kill();
  previewProc.kill();
}
