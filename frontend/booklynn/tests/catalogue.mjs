import assert from "node:assert/strict";
const url = "http://localhost:51482/api/v1";
const credentials = {
  email: crypto.randomUUID() + "@example.com",
  password: crypto.randomUUID(),
};
const post = (path) =>
  fetch(url + path, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(credentials),
  });
assert.equal((await post("/users/register")).status, 201);
const { accessToken } = await (await post("/auth/login")).json();
const result = await fetch(url + "/catalogue?q=Persuasion%20Jane%20Austen", {
  headers: { Authorization: "Bearer " + accessToken },
});
assert.equal(result.status, 200);
const list = await result.json();
assert.ok(list.some((b) => b.key && b.author && b.title));
console.log(list[0]);
