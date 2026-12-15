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
let s = await call("/setup", null, one.token);
const draft = {
  ...defaults,
  display: "Reader",
  title: "A Room",
  author: "Test",
  username: "test_" + crypto.randomUUID().slice(0, 8),
};
for (let step = 1; step <= 23; step++) {
  assert.equal(s.step, step);
  const next = advance(s, draft);
  s = await call("/setup", next, one.token);
  assert.deepEqual(await call("/setup", null, other), s);
  if (step === 2 || step === 23) await call("/setup", next, other, 409);
}
assert.ok(s.complete);
assert.equal((await call("/books", null, other)).length, 1);
assert.equal((await call("/books", null, two.token)).length, 0);
assert.equal((await call("/setup", null, two.token)).revision, 0);
assert.equal(
  await call("/setup/available?name=" + draft.username, null, two.token),
  false,
);
const { code } = await call(
  "/auth/recovery-code",
  { password: one.credentials.password },
  one.token,
);
one.credentials.password = crypto.randomUUID();
await call("/auth/recover", { code, password: one.credentials.password });
await call(
  "/auth/recover",
  { code, password: one.credentials.password },
  null,
  400,
);
assert.ok(await one.login());
console.log(
  "Registration, login, isolation, 23 saves, concurrent reads, conflicts, single book, recovery passed",
);
