import { test } from "node:test";
import assert from "node:assert/strict";
import { ChatLimiter, MAX_CHAT_LENGTH } from "../src/systems/chat.js";
import { containsBlockedText } from "../src/players/names.js";

test("messages are tidied and passed", () => {
  const chat = new ChatLimiter();
  assert.deepEqual(chat.check("a", "  hello   there\n ", 0), { ok: true, text: "hello there" });
});

test("empty and too long messages are refused", () => {
  const chat = new ChatLimiter();
  assert.equal(chat.check("a", "   ", 0).ok, false);
  assert.equal(chat.check("a", "x".repeat(MAX_CHAT_LENGTH + 1), 0).ok, false);
  assert.equal(chat.check("a", "x".repeat(MAX_CHAT_LENGTH), 0).ok, true);
});

test("rate limit: one per second, five per ten seconds, per player", () => {
  const chat = new ChatLimiter();
  assert.equal(chat.check("a", "one", 0).ok, true);
  assert.equal(chat.check("a", "too soon", 500).ok, false);
  assert.equal(chat.check("b", "someone else", 500).ok, true, "other players aren't slowed");
  for (const t of [1000, 2000, 3000, 4000]) assert.equal(chat.check("a", "ok", t).ok, true);
  assert.equal(chat.check("a", "sixth within ten seconds", 5000).ok, false);
  assert.equal(chat.check("a", "later", 10_500).ok, true, "allowed again once old ones age out");
});

test("blocked words, but not innocent words around them", () => {
  assert.equal(containsBlockedText("you retard"), true);
  assert.equal(containsBlockedText("r e t a r d"), true);
  assert.equal(containsBlockedText("r3tard!"), true);
  assert.equal(containsBlockedText("which ink do you use"), false);
  assert.equal(containsBlockedText("spicy carp for dinner"), false);
  assert.equal(containsBlockedText("damn, it got away"), false, "ordinary swearing is fine for this audience");
});
