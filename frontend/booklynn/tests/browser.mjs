import { chromium } from "playwright";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
const browser = await chromium.launch({
  channel: "chrome",
  args: ["--enable-unsafe-swiftshader"],
});
const p = await browser.newPage({ viewport: { width: 390, height: 844 } });
p.setDefaultTimeout(15000);
const errors = [];
p.on("pageerror", (e) => {
  errors.push(e.message);
  console.log(e.message.slice(0, 220));
});
p.on("console", (m) => {
  if (m.type() === "error") console.log(m.text().slice(0, 240));
});
const click = (label) => p.getByText(label, { exact: true }).click();
const fill = (key, value) => p.getByLabel(key, { exact: true }).fill(value);
try {
  await p.goto("http://localhost:51481");
  await p.getByText("Get Started").waitFor();
  await p.waitForTimeout(1450);
  await p.screenshot({ path: "landing.png" });
  assert.ok(await p.locator("canvas").count());
  await p
    .getByText(/Night|Day/)
    .first()
    .click();
  await click("Get Started");
  const email = randomUUID() + "@example.com",
    pw = randomUUID();
  await fill("Display name", "Mira");
  await fill("Email address", email);
  await fill("Password", pw);
  await fill("Confirm password", pw);
  await p.getByText(/I accept/).click();
  await click("Create Account");
  for (let n = 1; n <= 23; n++) {
    await p.getByText(new RegExp("CHAPTER\\s+0?" + n + "\\s+/")).waitFor();
    if (n === 6) {
      await click("Winter");
      await p.context().setOffline(true);
      await click("Continue");
      await p.getByText("Retry save").waitFor();
      await p.context().setOffline(false);
      continue;
    }
    if (n === 11) {
      await click("The Reader");
      await click("The Storykeeper");
    }
    if (n === 15) {
      await fill("Title", "Persuasion");
      await fill("Author", "Jane Austen");
    }
    if (n === 20) {
      await p.getByLabel("Next", { exact: true }).click();
      await p.getByText("Fox", { exact: true }).waitFor();
    }
    await click(
      n === 1 ? "Begin" : n === 23 ? "Enter My Sanctuary" : "Continue",
    );
  }
  await p.getByText("Welcome home, Mira").waitFor();
  await p
    .getByRole("button", { name: "Persuasion", exact: true })
    .first()
    .waitFor();
  const cookie = (await p.context().cookies()).find(
    (c) => c.name === "__Host-Booklynn",
  );
  assert.ok(cookie?.httpOnly && cookie.secure && cookie.sameSite === "Strict");
  await p.reload();
  await p.getByText("Welcome home, Mira").waitFor();
  await click("Sign out");
  await p.getByText("Get Started").waitFor();
  await p.waitForFunction(() => !localStorage.getItem("booklynn.session"));
  await p.getByText("Get Started").click({ trial: true });
  assert.ok(
    !(await p.context().cookies()).some((c) => c.name === "__Host-Booklynn"),
  );
  await click("I already have an account");
  await fill("Email address", email);
  await fill("Password", pw);
  await click("Sign In");
  await p.getByText("Welcome home, Mira").waitFor();
  await click("Sign out");
  await p.getByText("Get Started").waitFor();
  await p.evaluate(() => navigator.serviceWorker.ready);
  await p.context().setOffline(true);
  await p.reload();
  await p.getByText("Get Started").waitFor();
  assert.deepEqual(errors, []);
  console.log(
    "Chrome passed • landing, account, 23 steps, figurines, avatar, Home, sign out, login",
  );
} catch (e) {
  console.log((await p.locator("body").innerText()).slice(0, 600));
  throw e;
} finally {
  await browser.close();
}
