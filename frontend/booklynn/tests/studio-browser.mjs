import { spawn } from "node:child_process";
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
for (const title of [
  "Emma",
  "Persuasion",
  "Mansfield Park",
  "Northanger Abbey",
  "Sense and Sensibility",
  "Pride and Prejudice",
]) {
  await request(
    "/library",
    {
      operation: randomUUID(),
      action: "save",
      revision: 0,
      favorite: false,
      separateEdition: false,
      title,
      author: "Jane Austen",
      readingStatus: "TO_READ",
      currentPage: 0,
      totalPages: 300,
      details: { formats: "Physical" },
    },
    accessToken,
  );
}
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
let video, recording, ended;
try {
  await page.goto("http://localhost:51481");
  await click("I already have an account");
  await fill("Email address", credentials.email);
  await fill("Password", credentials.password);
  await click("Sign In");
  await wait("Welcome home, June");
  await tab("Shelves");
  if (process.env.RECORD_STUDIO) {
    video = spawn(
      "ffmpeg",
      [
        "-loglevel",
        "error",
        "-y",
        "-f",
        "image2pipe",
        "-framerate",
        "8",
        "-i",
        "-",
        "-c:v",
        "libx264",
        "-pix_fmt",
        "yuv420p",
        "dist-native/studio.mp4",
      ],
      { stdio: ["pipe", "ignore", "inherit"], windowsHide: true },
    );
    ended = new Promise((resolve) => video.once("close", resolve));
    recording = await page.context().newCDPSession(page);
    recording.on("Page.screencastFrame", ({ data, sessionId }) => {
      if (video.stdin.writable) video.stdin.write(Buffer.from(data, "base64"));
      recording.send("Page.screencastFrameAck", { sessionId }).catch(() => {});
    });
    await recording.send("Page.startScreencast", { format: "png" });
  }
  await click("Customize shelf");
  await click("Place figurine");
  await click("edge");
  await click("bun");
  await click("scarf");
  await click("+ leftArm");
  await click("Rainbow");
  await click("Shuffle");
  await click("Restore original");
  await click("+ leftArm");
  await click("Undo edit");
  await click("Redo edit");
  await fill("Describe a change", "Give her green eyes");
  await click("Preview AI edit");
  await wait("AI provider unavailable. Your model is unchanged.");
  await page
    .getByText("Show shelf", { exact: true })
    .evaluate((el) => el.scrollIntoView({ block: "center" }));
  await shot("studio");
  await click("Review and save");
  await click("Confirm and save");
  await wait("Approved version 1 saved.");
  await click("Show shelf");
  await click("Preview approved widget");
  await page.getByLabel("Rendered shelf snapshot").waitFor();
  await page
    .getByLabel("Rendered shelf snapshot")
    .evaluate((el) => el.scrollIntoView({ block: "center" }));
  await shot("widget");
  await click("Return to studio");
  await tab("Home");
  await wait("Welcome home, June");
  await shot("approved");
  await tab("Shelves");
  await click("Customize shelf");
  await wait("Version 1");
  await wait("Remove figurine");
  await click("Inspect figurine");
  await page
    .getByText("Show shelf", { exact: true })
    .evaluate((el) => el.scrollIntoView({ block: "center" }));
  await shot("reloaded");
  assert.deepEqual(errors, []);
  console.log(
    "Studio preview, undo, redo, unavailable provider, confirmation and reload passed",
  );
} finally {
  if (recording) {
    await recording.send("Page.stopScreencast");
    video.stdin.end();
    assert.equal(await ended, 0);
  }
  await browser.close();
}
