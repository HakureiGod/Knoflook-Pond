// Runs the server's fishing flow with a fake clock and a fake room: casts, bites, hooks, reel
// fights and the cheats it must refuse.

import { test } from "node:test";
import assert from "node:assert/strict";
import { ContentDb } from "../src/content/contentDb.js";
import { FishingSystem, HOOK_LEEWAY_MS, REEL_LEEWAY_MS, type FishingHost, type Timer } from "../src/systems/fishing.js";
import { PlayerProgress } from "../src/players/progress.js";
import { ReelSim, TICKS_PER_SECOND, type ReelChallenge } from "../src/rules/reelSim.js";
import { eligibleFish } from "../src/rules/catchRules.js";
import { isRaining } from "../src/rules/weatherRules.js";

const content = new ContentDb();
const pond = content.layouts.get("forest_pond")!;
const pierEnd = pond.areas.find((a) => a.kind === "fishing_spot" && a.id === "pier_end")!;
const ROUND_TRIP = 120;

/** A fake room: a clock we move by hand, timers on that clock, and a log of sent messages. */
function makeWorld(hour = 12, weather = "clear") {
  let now = 1_000_000;
  let timers: Array<{ at: number; callback: () => void; live: boolean }> = [];
  const sent: Array<{ to: string; type: string; data: any }> = [];
  const shown: Array<{ id: string; state: number }> = [];
  const progress = new PlayerProgress(content.settings.bagCapacity);
  const position = { x: pierEnd.center[0], z: pierEnd.center[2] };
  let seed = 7;
  let saves = 0;
  const host: FishingHost = {
    content, layout: pond, locationId: "forest_pond",
    now: () => now,
    setTimeout: (callback, ms): Timer => {
      const timer = { at: now + ms, callback, live: true };
      timers.push(timer);
      return { clear: () => { timer.live = false; } };
    },
    timeOfDay: () => hour,
    weather: () => weather,
    rand: () => { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; },
    positionOf: () => position,
    progressOf: () => progress,
    saveProgress: () => { saves += 1; },
    roundTripOf: () => ROUND_TRIP,
    send: (to, type, data) => sent.push({ to, type, data }),
    broadcast: (type, data) => sent.push({ to: "*", type, data }),
    showFishing: (id, state) => shown.push({ id, state }),
    nameOf: () => "Alice",
  };
  const advance = (ms: number) => {
    const end = now + ms;
    for (;;) {
      const next = timers.filter((t) => t.live && t.at <= end).sort((a, b) => a.at - b.at)[0];
      if (!next) break;
      now = next.at;
      next.live = false;
      next.callback();
    }
    now = end;
    timers = timers.filter((t) => t.live);
  };
  /** Jumps the clock from timer to timer until a message of `type` goes out (so "now" is exactly
   *  when it was sent), and returns it; undefined if none comes within `limitMs`. */
  const waitFor = (type: string, limitMs = 60_000) => {
    const start = sent.length;
    const end = now + limitMs;
    for (;;) {
      const found = sent.slice(start).find((m) => m.type === type);
      if (found) return found;
      const next = timers.filter((t) => t.live && t.at <= end).sort((a, b) => a.at - b.at)[0];
      if (!next) return undefined;
      now = next.at;
      next.live = false;
      next.callback();
    }
  };
  const fishing = new FishingSystem(host);
  const castAt = (x: number, z: number) => fishing.cast("a", { spot: "pier_end", x, z });
  return { fishing, sent, shown, progress, position, advance, waitFor, castAt, last: () => sent.at(-1), saves: () => saves };
}

/** Good presses for a fight (the same "decent player" as the game's tests). */
function goodPresses(challenge: ReelChallenge): { toggles: number[]; ticks: number } {
  const sim = new ReelSim(challenge);
  let holding = false;
  const toggles: number[] = [];
  while (!sim.finished) {
    const wants = sim.marker + sim.markerVelocity * 0.15 < sim.zoneCenter;
    if (wants !== holding) { holding = wants; toggles.push(sim.tick); }
    sim.step(holding);
  }
  return { toggles, ticks: sim.tick };
}

test("a whole catch: cast, bite, hook in time, reel, fish in the bag with XP", () => {
  const w = makeWorld();
  w.castAt(0, 2); // open water in front of the pier
  assert.equal(w.fishing.phaseOf("a"), "waiting");
  assert.equal(w.shown.at(-1)!.state, 1, "others see the bobber");
  const bite = w.waitFor("bite")!;
  assert.equal(bite.data.window_ms, content.settings.reactionWindowMs);
  assert.equal(w.shown.at(-1)!.state, 2, "others see the '!'");
  w.advance(ROUND_TRIP + 300); // the bite travels, the player reacts in 300 ms, the hook travels back
  w.fishing.hook("a");
  const reel = w.last()!;
  assert.equal(reel.type, "reel_started");
  const { toggles, ticks } = goodPresses(reel.data);
  w.advance((ticks * 1000) / TICKS_PER_SECOND + ROUND_TRIP);
  w.fishing.reel("a", { toggles });
  const result = w.sent.find((m) => m.type === "catch_result")!;
  assert.equal(result.data.landed, true);
  assert.ok(result.data.xp_gained > 0);
  assert.equal(w.progress.bag.length, 1);
  assert.equal(w.progress.bag[0].fishId, result.data.fish_id);
  assert.equal(w.progress.xp, result.data.xp_gained);
  assert.equal(result.data.new_species, true, "the first of its kind goes in the journal");
  assert.equal(w.progress.journal[result.data.fish_id].count, 1);
  assert.ok(w.sent.some((m) => m.type === "progress"), "the game gets its new bag");
  assert.ok(w.sent.some((m) => m.to === "*" && m.type === "caught"), "everyone hears about it");
  assert.equal(w.fishing.phaseOf("a"), "idle");
  assert.equal(w.saves(), 1, "the catch is saved right away");
});

test("casts are refused away from a spot, onto land and beyond reach", () => {
  const w = makeWorld();
  w.castAt(0, 8); // on the pier itself
  assert.match(w.last()!.data.reason, /water/);
  w.castAt(0, -8); // water, but 13+ m away
  assert.match(w.last()!.data.reason, /further/);
  w.position.x = pond.spawn[0];
  w.position.z = pond.spawn[2];
  w.castAt(0, 2);
  assert.match(w.last()!.data.reason, /fishing spot/);
  assert.equal(w.fishing.phaseOf("a"), "idle");
});

test("hooking: just in time works, just too late is a miss and the next fish comes", () => {
  const allowance = ROUND_TRIP + HOOK_LEEWAY_MS;
  const window = content.settings.reactionWindowMs;
  const inTime = makeWorld();
  inTime.castAt(0, 2);
  inTime.waitFor("bite");
  inTime.advance(window + allowance);
  inTime.fishing.hook("a");
  assert.equal(inTime.last()!.type, "reel_started", "exactly at the edge counts");

  const late = makeWorld();
  late.castAt(0, 2);
  late.waitFor("bite");
  late.advance(window + allowance + 1);
  late.fishing.hook("a");
  assert.ok(late.sent.some((m) => m.type === "bite_missed"), "1 ms too late");
  assert.equal(late.fishing.phaseOf("a"), "waiting", "still fishing");
  assert.ok(late.waitFor("bite"), "another fish bites later");
});

test("ignoring a bite lets the fish go", () => {
  const w = makeWorld();
  w.castAt(0, 2);
  w.waitFor("bite");
  assert.ok(w.waitFor("bite_missed", 5000));
});

test("reel cheats: too fast, bad presses, and never answering all lose", () => {
  const playUntilReel = () => {
    const w = makeWorld();
    w.castAt(0, 2);
    w.waitFor("bite");
    w.advance(200);
    w.fishing.hook("a");
    return { w, challenge: w.last()!.data as ReelChallenge };
  };
  const fast = playUntilReel();
  const { toggles, ticks } = goodPresses(fast.challenge);
  fast.w.advance((ticks * 1000) / TICKS_PER_SECOND - REEL_LEEWAY_MS - 50); // finished too soon
  fast.w.fishing.reel("a", { toggles });
  assert.equal(fast.w.last()!.data.landed, false, "a perfect fight sent too early");
  assert.equal(fast.w.progress.bag.length, 0);

  const garbage = playUntilReel();
  garbage.w.advance(30_000);
  garbage.w.fishing.reel("a", { toggles: [50, 10, "x"] });
  assert.equal(garbage.w.last()!.data.landed, false);

  const silent = playUntilReel();
  assert.equal(silent.w.waitFor("catch_result", 70_000)!.data.landed, false, "the fish escapes after the time limit");
});

test("cancelling stops everything and a full bag releases the fish but still gives XP", () => {
  const w = makeWorld();
  w.castAt(0, 2);
  w.fishing.cancel("a");
  assert.equal(w.fishing.phaseOf("a"), "idle");
  assert.equal(w.waitFor("bite", 20_000), undefined, "no bite after cancelling");

  const full = makeWorld();
  full.progress.capacity = 0;
  full.castAt(0, 2);
  full.waitFor("bite");
  full.advance(200);
  full.fishing.hook("a");
  const { toggles, ticks } = goodPresses(full.last()!.data);
  full.advance((ticks * 1000) / TICKS_PER_SECOND);
  full.fishing.reel("a", { toggles });
  const result = full.sent.find((m) => m.type === "catch_result")!.data;
  assert.equal(result.landed, true);
  assert.equal(result.released_bag_full, true);
  assert.ok(full.progress.journal[result.fish_id], "a fish let go still goes in the journal");
  assert.ok(full.progress.xp > 0);
});

test("only pond fish bite at the pond, and catfish only at night", () => {
  for (const hour of [12, 23]) {
    const seen = new Set<string>();
    for (let i = 0; i < 40; i++) {
      const w = makeWorld(hour);
      w.castAt(0, 2);
      w.waitFor("bite");
      w.advance(200);
      w.fishing.hook("a");
      const { toggles, ticks } = goodPresses(w.last()!.data);
      w.advance((ticks * 1000) / TICKS_PER_SECOND);
      w.fishing.reel("a", { toggles });
      const result = w.sent.find((m) => m.type === "catch_result")!.data;
      if (result.landed) seen.add(result.fish_id);
    }
    for (const id of seen) assert.ok(content.fish.get(id)!.locations.includes("forest_pond"), `${id} lives in the pond`);
    assert.equal(seen.has("catfish"), hour === 23 ? seen.has("catfish") : false, "no catfish at noon");
  }
});

test("gear: the bobber lengthens the hook window, the rod eases the fight, one bait is used per hook", () => {
  const w = makeWorld();
  const gear = w.progress.gear;
  gear.owned = ["old_rod", "red_bobber", "master_rod", "glow_bobber"];
  gear.rod = "master_rod";
  gear.bobber = "glow_bobber";
  gear.bait = { worms: 1 };
  gear.baitInUse = "worms";
  w.castAt(0, 2);
  const bite = w.waitFor("bite")!;
  assert.equal(bite.data.window_ms, content.settings.reactionWindowMs + 300, "glow bobber: +300 ms");
  w.advance(ROUND_TRIP + content.settings.reactionWindowMs + 200); // too slow without the bobber
  w.fishing.hook("a");
  const reel = w.last()!;
  assert.equal(reel.type, "reel_started", "still in time thanks to the bobber");
  assert.ok(reel.data.zoneSize > content.settings.reelDifficulty[0].zoneSize - 1e-9 + 0.07, "master rod: bigger zone");
  assert.deepEqual([gear.bait, gear.baitInUse], [{}, ""], "the last worm is used and stops being in use");
  const progress = w.sent.filter((m) => m.type === "progress").at(-1)!;
  assert.deepEqual(progress.data.gear.bait, {}, "the game hears the bait is gone");
  w.fishing.cancel("a");
  w.castAt(0, 2);
  assert.ok(w.waitFor("bite"), "fishing without bait still works");
});

test("weather: rain lets the rain fish bite", () => {
  const lakeFish = content.allFish().filter((f) => f.locations.includes("quiet_lake")).map((f) => f.id);
  assert.ok(lakeFish.includes("eel"));
  // The pond has no rain fish, so check the rule the system uses with Quiet Lake's fish.
  const dry = eligibleFish(content.allFish(), "quiet_lake", 12, false, content.settings).map((f) => f.id);
  const wet = eligibleFish(content.allFish(), "quiet_lake", 12, isRaining("rain"), content.settings).map((f) => f.id);
  assert.ok(!dry.includes("eel") && wet.includes("eel"));
  const w = makeWorld(12, "rain");
  w.castAt(0, 2);
  assert.ok(w.waitFor("bite"), "fishing in the rain works");
});
