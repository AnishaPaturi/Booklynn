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
const one = await account(),
  two = await account(),
  other = await one.login();
import { initial, emptyScene, sculpt, ordered } from "../src/library/rig.ts";
import * as T from "three";
for (const pose of ["standing", "leaning", "sitting", "edge", "reclining"]) {
  const mesh = sculpt(
    { ...initial, pose },
    new T.BoxGeometry(),
    new T.SphereGeometry(0.5),
    new Map(),
  );
  const box = new T.Box3().setFromObject(mesh);
  assert.ok(box.max.y > box.min.y);
  if (pose === "edge") {
    assert.ok(box.min.y < -0.43);
    assert.ok(box.max.z > 0.68);
  }
}
assert.deepEqual(
  ordered([{ id: "a" }, { id: "b" }], ["b"]).map((b) => b.id),
  ["b", "a"],
);
const path = "/studio/home";
const scene = {
  ...emptyScene,
  visible: true,
  figure: { ...initial, pose: "edge", leftArm: 40 },
};
const saved = await call(path, { revision: 0, scene }, one.token);
assert.deepEqual(saved.versions[0].scene, scene);
assert.deepEqual((await call(path, null, other)).versions, saved.versions);
assert.deepEqual((await call(path, null, two.token)).versions, []);
await call(path, { revision: 0, scene }, other, 409);
await call(
  path,
  { revision: 1, scene: { ...scene, figure: { ...scene.figure, x: 900 } } },
  other,
  400,
);
await call("/studio/" + crypto.randomUUID(), null, other, 404);
if (!saved.available) {
  const response = await call(
    path + "/edit",
    { figure: scene.figure, instruction: "Raise left arm", context: [] },
    other,
  );
  assert.match(response.limitation, /unavailable/);
  assert.deepEqual((await call(path, null, other)).versions, saved.versions);
}
const changed = await call(
  path,
  { revision: 1, scene: { ...scene, wood: "Walnut" } },
  other,
);
assert.equal(changed.versions.length, 2);
console.log(
  "Geometry, ordering, ownership, revision checks, validation and approved history passed. Provider configured:",
  saved.available,
);
