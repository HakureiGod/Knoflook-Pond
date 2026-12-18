import { test } from "node:test";
import assert from "node:assert/strict";
import { checkName } from "../src/players/names.js";

test("good names pass, tidied up", () => {
  assert.deepEqual(checkName("  Shiro  "), { ok: true, name: "Shiro" });
  assert.deepEqual(checkName("Sleepy   Carp 42"), { ok: true, name: "Sleepy Carp 42" });
  assert.deepEqual(checkName("Spicy Carp"), { ok: true, name: "Spicy Carp" });
});

test("length and characters", () => {
  assert.equal(checkName("ab").ok, false);
  assert.equal(checkName("a".repeat(17)).ok, false);
  assert.equal(checkName("Shiro!").ok, false);
  assert.equal(checkName("Shïro").ok, false);
  assert.equal(checkName(null).ok, false);
});

test("blocked words, also with look-alike digits and spaces", () => {
  assert.equal(checkName("big retard").ok, false);
  assert.equal(checkName("r3t4rd").ok, false);
  assert.equal(checkName("r e t a r d").ok, false);
  assert.equal(checkName("fag").ok, false);
});
