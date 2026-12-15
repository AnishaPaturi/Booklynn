import test from "node:test";
import assert from "node:assert/strict";
import {
  advance,
  previous,
  toggle,
  placements,
  defaults,
  steps,
} from "../src/model.ts";
test("23 steps, no extra screen", () => {
  let s = {
    step: 1,
    revision: 0,
    complete: false,
    answers: { ...defaults, display: "Test", author: "A", title: "B" },
  };
  for (let n = 1; n <= 23; n++) {
    assert.equal(s.step, n);
    assert.ok(steps[n]);
    s = advance(s, s.answers);
  }
  assert.equal(s.complete, true);
  assert.equal(s.step, 23);
});
for (const step of [3, 15])
  test("skip and restore " + step, () => {
    const s = advance({ step, answers: {} }, defaults, true);
    assert.equal(s.step, step + 2);
    assert.equal(previous(s), step);
  });
test("unique shelf slots and reversible removal", () => {
  const ids =
    "The Reader|Plant|The Storykeeper|Candle|Bookends|Photo frame|Ornament|Fairy lights";
  assert.equal(
    new Set(placements(ids).map((p) => p.shelf + "-" + p.x)).size,
    8,
  );
  assert.equal(placements(toggle(ids, "Plant")).length, 7);
});
test("incomplete book, time and handle rejected", () => {
  for (const step of [15, 18, 21])
    assert.throws(() =>
      advance(
        { step },
        {
          reminder: "On",
          time: "31:99",
          days: "Mon",
          display: "A",
          username: "@",
        },
      ),
    );
});
