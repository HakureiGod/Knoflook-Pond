// The stall keepers' daily requests: the same as the game's RequestRules
// (client/core/rules/request_rules.gd), checked by the shared rule vectors.

import type { FishDef, FishingSettings, RequestKeeper, RequestSettings } from "../content/definitions.js";

export interface DailyRequest {
  keeper: string;
  fish: string;
  count: number;
  coins: number;
  xp: number;
}

/** Whole days since 1 January 1970 on this computer's calendar: changes at local midnight. */
export function dayNumber(date: Date): number {
  return Math.floor(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()) / 86_400_000);
}

/** What `keeper` asks for on `day`, or null if no fish fits. The kinds take turns. */
export function requestFor(keeper: RequestKeeper, day: number, allFish: FishDef[], settings: FishingSettings, coinsFactor: number): DailyRequest | null {
  const pool = allFish.filter((f) => keeper.rarities.includes(f.rarity) && f.locations.some((id) => keeper.locations.includes(id)));
  if (pool.length === 0 || day < 0) return null;
  const salt = idHash(keeper.id);
  const fish = pool[(salt + day) % pool.length];
  const span = keeper.countMax - keeper.countMin + 1;
  const count = keeper.countMin + (scramble(salt, day) % Math.max(span, 1));
  return {
    keeper: keeper.id, fish: fish.id, count,
    coins: Math.max(Math.round((count * fish.basePrice * coinsFactor) / 5) * 5, 5),
    xp: count * settings.xpPerRarity[fish.rarity],
  };
}

export function requestsFor(day: number, requests: RequestSettings, allFish: FishDef[], settings: FishingSettings): DailyRequest[] {
  return requests.keepers.map((k) => requestFor(k, day, allFish, settings, requests.coinsFactor)).filter((r): r is DailyRequest => r !== null);
}

/** Which fish are handed over: the `count` lightest of that kind, or none if there aren't enough. */
export function handOver(bag: ReadonlyArray<{ uid: number; fishId: string; weightKg: number }>, fishId: string, count: number): number[] {
  const matching = bag.filter((f) => f.fishId === fishId);
  if (matching.length < count) return [];
  return matching.sort((a, b) => a.weightKg - b.weightKg || a.uid - b.uid).slice(0, count).map((f) => f.uid);
}

export function idHash(id: string): number {
  let value = 7;
  for (let i = 0; i < id.length; i++) value = (value * 31 + id.charCodeAt(i)) % 65521;
  return value;
}

export function scramble(salt: number, day: number): number {
  let value = (salt + day * 40503) % 65521;
  value = (value * 28411 + 13849) % 65521;
  return Math.floor(((value * value + 17) % 65521) / 7);
}
