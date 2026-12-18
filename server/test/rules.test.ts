// Server-side checks of the rules that use chance (the game's random generator differs from the
// server's, so these check the odds, like client/tests/test_catch_rules.gd), plus the pinned reel case.

import { test } from "node:test";
import assert from "node:assert/strict";
import { ContentDb } from "../src/content/contentDb.js";
import { eligibleFish, rollBiteDelay, rollFish, rollWeight } from "../src/rules/catchRules.js";
import { ReelSim, withSeed } from "../src/rules/reelSim.js";

const content = new ContentDb();
const settings = content.settings;

/** A small seeded generator (mulberry32), so these tests give the same result every run. */
function seeded(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

test("rarity shares follow the weights", () => {
  const pond = eligibleFish(content.allFish(), "forest_pond", 12, false, settings); // all four rarities but rare
  const rand = seeded(42);
  const counts = [0, 0, 0, 0];
  const rolls = 20000;
  for (let i = 0; i < rolls; i++) counts[rollFish(pond, settings, rand)!.rarity] += 1;
  const present = [0, 1, 3]; // catfish (rare) only bites at night
  const total = present.reduce((sum, r) => sum + settings.rarityWeights[r], 0);
  for (const r of present) {
    const expected = settings.rarityWeights[r] / total;
    assert.ok(Math.abs(counts[r] / rolls - expected) < 0.015, `rarity ${r}: ${counts[r] / rolls} vs ${expected}`);
  }
  assert.equal(counts[2], 0, "no rare fish at noon in the pond");
});

test("nothing to catch gives null", () => {
  assert.equal(rollFish([], settings, Math.random), null);
});

test("weights stay in range and lean small", () => {
  const pike = content.fish.get("pike")!;
  const rand = seeded(7);
  let belowMiddle = 0;
  for (let i = 0; i < 5000; i++) {
    const w = rollWeight(pike, rand);
    assert.ok(w >= pike.weightKgMin - 1e-9 && w <= pike.weightKgMax + 1e-9, `${w} in range`);
    if (w < (pike.weightKgMin + pike.weightKgMax) / 2) belowMiddle += 1;
  }
  assert.ok(belowMiddle / 5000 > 0.65, "most pike are on the small side");
});

test("bite delays stay in range", () => {
  const rand = seeded(3);
  for (let i = 0; i < 1000; i++) {
    const d = rollBiteDelay(settings, rand);
    assert.ok(d >= settings.biteDelayMin && d <= settings.biteDelayMax);
  }
});

test("the pinned reel fight ends on tick 224, like the game's test", () => {
  const challenge = withSeed(settings.reelDifficulty[0], 2024);
  const sim = new ReelSim(challenge);
  let holding = false;
  const toggles: number[] = [];
  while (!sim.finished) {
    const wants = sim.marker + sim.markerVelocity * 0.15 < sim.zoneCenter;
    if (wants !== holding) {
      holding = wants;
      toggles.push(sim.tick);
    }
    sim.step(holding);
  }
  const replayed = ReelSim.replay(challenge, toggles);
  assert.equal(replayed.landed, true);
  assert.equal(replayed.tick, 224);
});

test("tampered presses lose, and seed 0 becomes 1", () => {
  const challenge = withSeed(settings.reelDifficulty[0], 31);
  assert.equal(ReelSim.replay(challenge, [10, 10, 20]).landed, false, "out of order");
  assert.equal(ReelSim.replay(challenge, [-5, 10]).landed, false, "negative");
  assert.equal(ReelSim.replay(challenge, [2.5]).landed, false, "not a whole number");
  assert.equal(withSeed(settings.reelDifficulty[0], 0).seed, 1);
});
