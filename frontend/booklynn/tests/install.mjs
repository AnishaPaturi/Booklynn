import { chromium } from "playwright";
import assert from "node:assert/strict";
const ctx = await chromium.launchPersistentContext("", {
  channel: "chrome",
  headless: true,
});
try {
  const p = await ctx.newPage();
  await p.goto("http://localhost:51481");
  await p.evaluate(() => navigator.serviceWorker.ready);
  const c = await ctx.newCDPSession(p);
  const result = await c.send("Page.getInstallabilityErrors");
  console.log(result);
  assert.deepEqual(result.installabilityErrors, []);
  const urls = await p.evaluate(async () =>
    (await (await caches.open((await caches.keys())[0])).keys()).map(
      (x) => x.url,
    ),
  );
  assert.ok(urls.length > 3 && !urls.some((x) => x.includes("/api/")));
  console.log("Verified shell cache, no API entries");
} finally {
  await ctx.close();
}
