// Checks the server's rules against the game's: client/tests/vectors/rule_vectors.json holds fixed
// inputs with the exact answers the Godot code gives (rebuilt with
// client/tests/tools/export_rule_vectors.gd). Every answer here must match, to the last decimal.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { ContentDb } from "../src/content/contentDb.js";
import { eligibleFish, hourInRange, isHookInTime } from "../src/rules/catchRules.js";
import { ReelSim, withSeed } from "../src/rules/reelSim.js";
import { sellPrice } from "../src/rules/economyRules.js";
import { catchXp, levelInfo } from "../src/rules/progressionRules.js";
import { refusalReason } from "../src/rules/travelRules.js";
import { buyRefusal } from "../src/rules/cosmeticRules.js";
import * as gearRules from "../src/rules/gearRules.js";
import { weatherAt, weatherForSpell } from "../src/rules/weatherRules.js";
import { skipCount } from "../src/rules/skipRules.js";
import { placeRefusal } from "../src/rules/propRules.js";
import { board } from "../src/rules/recordRules.js";
import { newlyEarned, progress as achievementProgress, target } from "../src/rules/achievementRules.js";
import { dayNumber, handOver, requestsFor } from "../src/rules/requestRules.js";

const here = dirname(fileURLToPath(import.meta.url));
// eslint-disable-next-line @typescript-eslint/no-explicit-any
const vectors: any = JSON.parse(readFileSync(resolve(here, "../../client/tests/vectors/rule_vectors.json"), "utf8"));
const content = new ContentDb();
const settings = content.settings;

test("the shared data loads without errors", () => {
  assert.deepEqual(content.errors, []);
  assert.equal(content.fish.size, 25);
});

test("xorshift numbers match", () => {
  for (const v of vectors.xorshift) {
    const sim = new ReelSim(withSeed(settings.reelDifficulty[0], 1));
    sim.rngState = v.seed;
    const numbers = Array.from({ length: 10 }, () => sim.nextRandom());
    assert.deepEqual(numbers, v.numbers, `seed ${v.seed}`);
  }
});

test("hour ranges match", () => {
  for (const v of vectors.hour_in_range) {
    assert.equal(hourInRange(v.hour, [v.from, v.to]), v.expected, `${v.hour} in [${v.from}, ${v.to})`);
  }
});

test("eligible fish match for every location, hour and weather", () => {
  for (const v of vectors.eligible) {
    const ids = eligibleFish(content.allFish(), v.location, v.hour, v.raining, settings).map((f) => f.id);
    assert.deepEqual(ids, v.fish, `${v.location} at ${v.hour}, rain ${v.raining}`);
  }
});

test("hook window matches", () => {
  for (const v of vectors.hook) assert.equal(isHookInTime(v.ms, settings), v.expected, `${v.ms} ms`);
});

test("prices and catch XP match for every fish", () => {
  for (const v of vectors.fish_values) {
    const fish = content.fish.get(v.fish)!;
    assert.equal(sellPrice(fish, v.weight, settings), v.price, `price of ${v.fish} at ${v.weight} kg`);
    assert.equal(catchXp(fish, v.weight, settings), v.xp, `xp of ${v.fish} at ${v.weight} kg`);
  }
});

test("levels match", () => {
  for (const v of vectors.levels) {
    assert.deepEqual(levelInfo(v.xp, settings), { level: v.level, into: v.into, needed: v.needed }, `${v.xp} XP`);
  }
});

test("travel answers match", () => {
  for (const v of vectors.travel) {
    assert.equal(refusalReason(content, v.location, v.xp, v.skip), v.reason, `${v.location} with ${v.xp} XP, skip ${v.skip}`);
  }
});

test("reel fights end exactly the same", () => {
  assert.ok(vectors.reel.length >= 60);
  for (const v of vectors.reel) {
    const label = `rarity ${v.rarity}, seed ${v.seed}, ${v.pattern}`;
    const sim = ReelSim.replay(withSeed(settings.reelDifficulty[v.rarity], v.seed), v.toggles);
    assert.equal(sim.landed, v.landed, `${label}: landed`);
    assert.equal(sim.tick, v.tick, `${label}: end tick`);
    assert.equal(sim.progress, v.progress, `${label}: progress`);
    assert.equal(sim.zoneCenter, v.zone_center, `${label}: zone position`);
    assert.equal(sim.marker, v.marker, `${label}: marker position`);
    assert.equal(sim.markerVelocity, v.marker_velocity, `${label}: marker speed`);
  }
});

test("buying clothes matches for every item, amount of money and owned state", () => {
  assert.ok(vectors.cosmetic_buy.length > 0);
  for (const v of vectors.cosmetic_buy) {
    assert.equal(buyRefusal(content.cosmetics.items.get(v.item), v.money, v.owned), v.reason, `${v.item} with ${v.money} coins, owning ${v.owned}`);
  }
});

test("buying gear matches for every item, amount of money and gear owned", () => {
  assert.ok(vectors.gear_buy.length > 0);
  for (const v of vectors.gear_buy) {
    const gear = gearRules.gearFromData(v.gear);
    assert.equal(gearRules.buyRefusal(content.gear.items.get(v.item), v.money, gear, content.gear), v.reason, `${v.item} with ${v.money} coins, gear ${JSON.stringify(v.gear)}`);
  }
});

test("gear effects match: reel fights, hook windows, bait and bag sizes", () => {
  const e = vectors.gear_effects;
  for (const v of e.reel) {
    const base = withSeed(settings.reelDifficulty[v.rarity], 12345);
    const c = gearRules.reelChallenge(base, content.gear.items.get(v.rod));
    assert.deepEqual([c.zoneSize, c.fillPerSecond, c.fishSpeed, c.drainPerSecond, c.seed],
      [v.zone_size, v.fill_per_second, v.fish_speed, v.drain_per_second, v.seed], `${v.rod} rarity ${v.rarity}`);
  }
  for (const v of e.hook) assert.equal(gearRules.hookWindowMs(settings, content.gear.items.get(v.bobber)), v.window_ms, v.bobber);
  for (const v of e.bait) {
    const bait = content.gear.items.get(v.bait);
    assert.deepEqual(gearRules.biteDelayRange(settings, bait), [v.delay_min, v.delay_max], `delay with '${v.bait}'`);
    assert.deepEqual(gearRules.rarityWeights(settings, bait), v.weights, `weights with '${v.bait}'`);
  }
  for (const v of e.bags) {
    assert.equal(gearRules.bagCapacity(settings, gearRules.gearFromData({ owned: v.owned }), content.gear), v.capacity, `bags ${v.owned}`);
  }
});

test("weather matches for every spell and seed", () => {
  for (const v of vectors.weather.spells) {
    const states = v.states.map((_: string, spell: number) => weatherForSpell(v.seed, spell, content.weather));
    assert.deepEqual(states, v.states, `seed ${v.seed}`);
  }
  for (const v of vectors.weather.times) assert.equal(weatherAt(v.seed, v.hours, content.weather), v.weather, `${v.hours} h`);
});

test("skip counts match for every angle, throw and luck", () => {
  assert.ok(vectors.skips.length > 100);
  for (const v of vectors.skips) assert.equal(skipCount(v.angle, v.power, v.luck), v.skips, `${v.angle}° ${v.power} luck ${v.luck}`);
});

test("prop placement answers match", () => {
  assert.ok(vectors.prop_place.length > 100);
  for (const v of vectors.prop_place) {
    assert.equal(placeRefusal(v.prop, v.owned, v.out, v.distance, v.nearest), v.refusal, JSON.stringify(v));
  }
});

test("record boards match", () => {
  assert.equal(vectors.records.length, 5);
  for (const v of vectors.records) {
    assert.deepEqual(board(v.entries, v.fish_order, v.me), v.board, `me ${v.me}, ${v.entries.length} players`);
  }
});

test("achievements match", () => {
  assert.ok(vectors.achievements.length >= 6);
  for (const v of vectors.achievements) {
    assert.deepEqual(newlyEarned(content.achievements, v.facts, v.earned, content.allFish()), v.new);
    assert.deepEqual(content.achievements.map((a) => achievementProgress(a, v.facts, content.allFish())), v.progress);
    assert.deepEqual(content.achievements.map((a) => target(a, content.allFish())), v.targets);
  }
});

test("daily requests match", () => {
  assert.ok(vectors.requests.length > 60);
  for (const v of vectors.requests) {
    assert.deepEqual(requestsFor(v.day, content.requests, content.allFish(), content.settings), v.requests, `day ${v.day}`);
  }
  for (const v of vectors.hand_over) {
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const bag = v.bag.map((f: any) => ({ uid: f.uid, fishId: f.fish_id, weightKg: f.weight_kg }));
    assert.deepEqual(handOver(bag, v.fish, v.count), v.uids, `${v.count} perch`);
  }
  for (const v of vectors.day_numbers) assert.equal(dayNumber(new Date(v.date[0], v.date[1] - 1, v.date[2], 23, 59)), v.day);
});
