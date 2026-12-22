// Fishing on the server, per player: cast -> (secret fish, bite time) -> bite -> hook -> reel ->
// catch. Mirrors LocalAuthority's flow, but every check uses the server's own clock and data:
// - cast: standing in the named fishing spot, bobber on water, within casting range
// - hook: reaction measured here, allowing for the player's measured round trip
// - reel: the presses are replayed with ReelSim; a fight can't end faster than it takes to play
// Gear (GearRules): the bait in use when casting sets the bite wait and rare-fish chances and one
// is used when a fish is hooked; the bobber lengthens the hook window; the rod eases the fight.
// The room provides the outside world through FishingHost, so tests can run it with a fake clock.

import type { ContentDb } from "../content/contentDb.js";
import type { FishDef } from "../content/definitions.js";
import { areaAt, isWater, type Layout } from "../content/layouts.js";
import { eligibleFish, hourInRange, rollBiteDelay, rollFish, rollWeight, type Rand } from "../rules/catchRules.js";
import { MAX_TICKS, ReelSim, TICKS_PER_SECOND, withSeed, type ReelChallenge } from "../rules/reelSim.js";
import { catchXp, levelFor } from "../rules/progressionRules.js";
import { isRaining } from "../rules/weatherRules.js";
import { biteDelayRange, hookWindowMs, rarityWeights, reelChallenge } from "../rules/gearRules.js";
import type { PlayerProgress } from "../players/progress.js";
import { Msg } from "../protocol.js";

/** The longest cast (client/features/fishing/fishing_controller.gd MAX_DISTANCE), plus leeway. */
export const MAX_CAST_DISTANCE = 11.0 + 1.0;
/** Extra time allowed on top of the player's round trip when hooking. */
export const HOOK_LEEWAY_MS = 100;
/** The round-trip allowance never goes above this, so a faked slow connection gains little. */
export const MAX_NETWORK_ALLOWANCE_MS = 600;
/** Allowance for a reel fight reported a little faster than real time. */
export const REEL_LEEWAY_MS = 400;
export const REEL_TIMEOUT_EXTRA_MS = 5000;

/** What others see in the room state (PlayerSchema.fishing). */
export const FishingState = { none: 0, waiting: 1, biting: 2, fighting: 3 } as const;

export interface Timer {
  clear(): void;
}

export interface FishingHost {
  content: ContentDb;
  layout: Layout;
  locationId: string;
  now(): number;
  setTimeout(callback: () => void, ms: number): Timer;
  timeOfDay(): number;
  /** The weather now (rain lets rain fish bite). */
  weather(): string;
  rand: Rand;
  /** Where the server last accepted this player's position. */
  positionOf(sessionId: string): { x: number; z: number } | undefined;
  progressOf(sessionId: string): PlayerProgress | undefined;
  /** Stores the player's progress (after a catch). */
  saveProgress(sessionId: string): void;
  /** The player's measured round trip in ms. */
  roundTripOf(sessionId: string): number;
  send(sessionId: string, type: string, data: unknown): void;
  broadcast(type: string, data: unknown): void;
  /** Shows the player's fishing to everyone (state + bobber position). */
  showFishing(sessionId: string, state: number, bobberX: number, bobberZ: number): void;
  nameOf(sessionId: string): string;
  /** A fish was landed (for the contest). */
  landed?(sessionId: string, fishId: string, weightKg: number): void;
}

type Phase = "idle" | "waiting" | "biting" | "reeling";

interface Cast {
  phase: Phase;
  castId: number;
  spotId: string;
  bobberX: number;
  bobberZ: number;
  fish: FishDef | null;
  weightKg: number;
  biteAt: number;
  challenge: ReelChallenge | null;
  reelStartedAt: number;
  timer: Timer | null;
  /** The bait in use when the cast started ("" = none). */
  bait: string;
}

export class FishingSystem {
  private casts = new Map<string, Cast>();
  private nextCastId = 1;

  constructor(private host: FishingHost) {}

  phaseOf(sessionId: string): Phase {
    return this.casts.get(sessionId)?.phase ?? "idle";
  }

  /** `cast` message: start fishing at `spot` with the bobber at (x, z). */
  cast(sessionId: string, data: { spot?: unknown; x?: unknown; z?: unknown }): void {
    const refuse = (reason: string) => this.host.send(sessionId, Msg.castRefused, { reason });
    if (this.phaseOf(sessionId) !== "idle") return refuse("You are already fishing.");
    const position = this.host.positionOf(sessionId);
    const spotId = typeof data?.spot === "string" ? data.spot : "";
    const x = data?.x, z = data?.z;
    if (!position || typeof x !== "number" || typeof z !== "number" || !Number.isFinite(x) || !Number.isFinite(z)) {
      return refuse("That cast didn't make sense to the server.");
    }
    if (!areaAt(this.host.layout, "fishing_spot", position.x, position.z, spotId)) return refuse("You need to stand at a fishing spot.");
    if (!isWater(this.host.layout, x, z)) return refuse("The bobber has to land in the water.");
    if (Math.hypot(x - position.x, z - position.z) > MAX_CAST_DISTANCE) return refuse("That's further than you can cast.");
    const cast: Cast = {
      phase: "waiting", castId: this.nextCastId++, spotId, bobberX: x, bobberZ: z,
      fish: null, weightKg: 0, biteAt: 0, challenge: null, reelStartedAt: 0, timer: null,
      bait: this.host.progressOf(sessionId)?.gear.baitInUse ?? "",
    };
    this.casts.set(sessionId, cast);
    this.host.showFishing(sessionId, FishingState.waiting, x, z);
    this.scheduleBite(sessionId, cast);
  }

  /** `cancel_cast` message, leaving the room, or travelling. */
  cancel(sessionId: string): void {
    const cast = this.casts.get(sessionId);
    if (!cast) return;
    cast.timer?.clear();
    this.casts.delete(sessionId);
    this.host.showFishing(sessionId, FishingState.none, 0, 0);
  }

  /** `hook` message: in time starts the reel fight, too late is a miss. */
  hook(sessionId: string): void {
    const cast = this.casts.get(sessionId);
    if (!cast || cast.phase !== "biting" || !cast.fish) return;
    const settings = this.host.content.settings;
    const reaction = this.host.now() - cast.biteAt - this.networkAllowance(sessionId);
    if (reaction > this.hookWindow(sessionId)) {
      this.miss(sessionId, cast);
      return;
    }
    cast.timer?.clear();
    cast.phase = "reeling";
    const progress = this.host.progressOf(sessionId);
    const base = withSeed(settings.reelDifficulty[cast.fish.rarity], Math.floor(this.host.rand() * 4294967296));
    cast.challenge = reelChallenge(base, this.host.content.gear.items.get(progress?.gear.rod ?? ""));
    if (progress && this.useBait(progress, cast.bait)) {
      this.host.saveProgress(sessionId);
      this.host.send(sessionId, Msg.progress, progress.toMessage());
    }
    cast.reelStartedAt = this.host.now();
    this.host.showFishing(sessionId, FishingState.fighting, cast.bobberX, cast.bobberZ);
    this.host.send(sessionId, Msg.reelStarted, cast.challenge);
    const timeoutMs = (MAX_TICKS / TICKS_PER_SECOND) * 1000 + REEL_TIMEOUT_EXTRA_MS + this.networkAllowance(sessionId);
    cast.timer = this.host.setTimeout(() => {
      if (this.casts.get(sessionId) === cast && cast.phase === "reeling") this.finish(sessionId, cast, false);
    }, timeoutMs);
  }

  /** `reel` message: the presses of the fight, replayed here to decide the catch. */
  reel(sessionId: string, data: { toggles?: unknown }): void {
    const cast = this.casts.get(sessionId);
    if (!cast || cast.phase !== "reeling" || !cast.challenge) return;
    const toggles = Array.isArray(data?.toggles) && data.toggles.length <= 5000 ? data.toggles : null;
    const sim = toggles && toggles.every((t) => typeof t === "number") ? ReelSim.replay(cast.challenge, toggles as number[]) : null;
    const fightMs = sim ? (sim.tick * 1000) / TICKS_PER_SECOND : Infinity;
    const realMs = this.host.now() - cast.reelStartedAt;
    const landed = !!sim && sim.landed && realMs + REEL_LEEWAY_MS >= fightMs;
    this.finish(sessionId, cast, landed);
  }

  private scheduleBite(sessionId: string, cast: Cast): void {
    const { content } = this.host;
    const bait = content.gear.items.get(cast.bait);
    const candidates = eligibleFish(content.allFish(), this.host.locationId, this.host.timeOfDay(), isRaining(this.host.weather()), content.settings);
    cast.fish = rollFish(candidates, content.settings, this.host.rand, rarityWeights(content.settings, bait));
    if (!cast.fish) return; // nothing bites here right now
    cast.weightKg = rollWeight(cast.fish, this.host.rand);
    const delayMs = rollBiteDelay(content.settings, this.host.rand, biteDelayRange(content.settings, bait)) * 1000;
    cast.timer = this.host.setTimeout(() => {
      if (this.casts.get(sessionId) !== cast || cast.phase !== "waiting") return;
      cast.phase = "biting";
      cast.biteAt = this.host.now();
      this.host.showFishing(sessionId, FishingState.biting, cast.bobberX, cast.bobberZ);
      this.host.send(sessionId, Msg.bite, { window_ms: this.hookWindow(sessionId) });
      cast.timer = this.host.setTimeout(() => {
        if (this.casts.get(sessionId) === cast && cast.phase === "biting") this.miss(sessionId, cast);
      }, this.hookWindow(sessionId) + this.networkAllowance(sessionId) + 50);
    }, delayMs);
  }

  /** The fish got away; the next one comes on the same cast. */
  private miss(sessionId: string, cast: Cast): void {
    cast.timer?.clear();
    cast.phase = "waiting";
    this.host.showFishing(sessionId, FishingState.waiting, cast.bobberX, cast.bobberZ);
    this.host.send(sessionId, Msg.biteMissed, {});
    this.scheduleBite(sessionId, cast);
  }

  private finish(sessionId: string, cast: Cast, landed: boolean): void {
    cast.timer?.clear();
    this.casts.delete(sessionId);
    this.host.showFishing(sessionId, FishingState.none, 0, 0);
    const progress = this.host.progressOf(sessionId);
    if (!landed || !cast.fish || !progress) {
      this.host.send(sessionId, Msg.catchResult, { landed: false });
      return;
    }
    const settings = this.host.content.settings;
    const now = Math.floor(this.host.now() / 1000);
    const caught = progress.addFish(cast.fish.id, cast.weightKg, now);
    const journal = progress.recordCatch(cast.fish.id, cast.weightKg, now);
    if (hourInRange(this.host.timeOfDay(), settings.conditionHours.night)) progress.addStat("night_fish");
    if (isRaining(this.host.weather())) progress.addStat("rain_fish");
    const levelBefore = levelFor(progress.xp, settings);
    const xpGained = catchXp(cast.fish, cast.weightKg, settings);
    progress.xp += xpGained;
    const levelAfter = levelFor(progress.xp, settings);
    this.host.saveProgress(sessionId);
    // The new bag first, so the catch card can already show it.
    this.host.send(sessionId, Msg.progress, progress.toMessage());
    this.host.send(sessionId, Msg.catchResult, {
      landed: true,
      fish_id: cast.fish.id,
      weight_kg: cast.weightKg,
      uid: caught?.uid ?? 0,
      released_bag_full: caught === null,
      new_species: journal.newSpecies,
      new_record: journal.newRecord,
      xp_gained: xpGained,
      new_level: levelAfter > levelBefore ? levelAfter : 0,
    });
    this.host.broadcast(Msg.caught, {
      id: sessionId, name: this.host.nameOf(sessionId), fish_id: cast.fish.id, weight_kg: cast.weightKg, rarity: cast.fish.rarity,
    });
    this.host.landed?.(sessionId, cast.fish.id, cast.weightKg);
  }

  /** The hook window with the player's bobber. */
  private hookWindow(sessionId: string): number {
    const bobber = this.host.content.gear.items.get(this.host.progressOf(sessionId)?.gear.bobber ?? "");
    return hookWindowMs(this.host.content.settings, bobber);
  }

  /** Uses one of the cast's bait; the last one stops being in use. True if one was used. */
  private useBait(progress: PlayerProgress, bait: string): boolean {
    const gear = progress.gear;
    if (!bait || (gear.bait[bait] ?? 0) <= 0) return false;
    gear.bait[bait] -= 1;
    if (gear.bait[bait] <= 0) {
      delete gear.bait[bait];
      if (gear.baitInUse === bait) gear.baitInUse = "";
    }
    return true;
  }

  /** The player's round trip (bite out, hook back) plus a little, capped. */
  private networkAllowance(sessionId: string): number {
    return Math.min(Math.max(this.host.roundTripOf(sessionId), 0) + HOOK_LEEWAY_MS, MAX_NETWORK_ALLOWANCE_MS);
  }
}
