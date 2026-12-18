// What bites, mirroring client/core/rules/catch_rules.gd. `rand` returns a number in [0, 1).

import type { FishDef, FishingSettings } from "../content/definitions.js";

export type Rand = () => number;

/** Fish that can bite at `locationId` at `hour` (0-24), given the weather. */
export function eligibleFish(fish: FishDef[], locationId: string, hour: number, raining: boolean, settings: FishingSettings): FishDef[] {
  return fish.filter((f) => f.locations.includes(locationId) && conditionsMet(f, hour, raining, settings));
}

/** A fish with conditions bites when ANY of them holds (e.g. eel: night OR rain). */
export function conditionsMet(fish: FishDef, hour: number, raining: boolean, settings: FishingSettings): boolean {
  if (fish.conditions.length === 0) return true;
  for (const condition of fish.conditions) {
    if (condition === "rain") {
      if (raining) return true;
    } else if (condition in settings.conditionHours && hourInRange(hour, settings.conditionHours[condition])) {
      return true;
    }
  }
  return false;
}

/** True if `hour` lies in [from, to). Ranges may wrap past midnight (from > to). */
export function hourInRange(hour: number, [from, to]: [number, number]): boolean {
  if (from <= to) return hour >= from && hour < to;
  return hour >= from || hour < to;
}

/** First a rarity by its weight (only rarities present count), then a fish of it with equal chance. */
export function rollFish(candidates: FishDef[], settings: FishingSettings, rand: Rand,
  weights: readonly number[] = settings.rarityWeights): FishDef | null {
  if (candidates.length === 0) return null;
  const byRarity = new Map<number, FishDef[]>();
  for (const fish of candidates) {
    if (!byRarity.has(fish.rarity)) byRarity.set(fish.rarity, []);
    byRarity.get(fish.rarity)!.push(fish);
  }
  let total = 0;
  for (const rarity of byRarity.keys()) total += weights[rarity];
  let pick = rand() * total;
  let chosen = byRarity.keys().next().value as number;
  for (const rarity of byRarity.keys()) {
    pick -= weights[rarity];
    if (pick < 0) {
      chosen = rarity;
      break;
    }
  }
  const pool = byRarity.get(chosen)!;
  return pool[Math.floor(rand() * pool.length)];
}

/** A weight between the fish's min and max; small fish are more common than big ones. */
export function rollWeight(fish: FishDef, rand: Rand): number {
  const t = rand() ** 2;
  return snapped(fish.weightKgMin + (fish.weightKgMax - fish.weightKgMin) * t, 0.01);
}

/** Seconds until a fish bites; `range` (min, max) replaces the data's, e.g. with bait. */
export function rollBiteDelay(settings: FishingSettings, rand: Rand,
  [min, max]: [number, number] = [settings.biteDelayMin, settings.biteDelayMax]): number {
  return min + rand() * (max - min);
}

/** True if a reaction of `reactionMs` after the bite is quick enough. */
export function isHookInTime(reactionMs: number, settings: FishingSettings): boolean {
  return reactionMs >= 0 && reactionMs <= settings.reactionWindowMs;
}

/** Godot's snappedf. */
export function snapped(value: number, step: number): number {
  return Math.floor(value / step + 0.5) * step;
}
