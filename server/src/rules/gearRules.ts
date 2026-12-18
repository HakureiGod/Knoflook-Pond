// Buying and using fishing gear, and what gear does to fishing, mirroring
// client/core/rules/gear_rules.gd and GearState (same messages; checked by the shared rule vectors).
// Without gear (starter rod and bobber, no bait) every value equals the plain one from fishing.json.

import type { FishingSettings, Gear, GearItem, GearOptions, ReelDifficulty } from "../content/definitions.js";
import type { ReelChallenge } from "./reelSim.js";

/** The biggest reel zone any rod can make (share of the bar). */
export const MAX_ZONE = 0.6;

const items = (options: GearOptions) => [...options.items.values()];

export function starterOf(options: GearOptions, kind: string): GearItem | undefined {
  return items(options).find((i) => i.kind === kind && i.starter);
}

/** The bag upgrade that must be owned before `bag` can be bought (undefined for the first). */
export function previousBag(options: GearOptions, bag: GearItem): GearItem | undefined {
  let previous: GearItem | undefined;
  for (const item of items(options).filter((i) => i.kind === "bag")) {
    if (item.id === bag.id) return previous;
    previous = item;
  }
  return undefined;
}

/** A gear record from saved or sent data (the game's GearState.from_dict), unchecked. */
export function gearFromData(data: unknown): Gear {
  const d = data !== null && typeof data === "object" ? (data as Record<string, unknown>) : {};
  const owned: string[] = [];
  for (const id of Array.isArray(d.owned) ? d.owned : []) if (typeof id === "string" && !owned.includes(id)) owned.push(id);
  const bait: Record<string, number> = {};
  const baitData = d.bait !== null && typeof d.bait === "object" ? (d.bait as Record<string, unknown>) : {};
  for (const [id, count] of Object.entries(baitData)) {
    if (typeof count === "number" && Number.isFinite(count) && Math.trunc(count) > 0) bait[id] = Math.trunc(count);
  }
  const str = (v: unknown) => (typeof v === "string" ? v : "");
  return { owned, bait, rod: str(d.rod), bobber: str(d.bobber), baitInUse: str(d.bait_in_use ?? d.baitInUse) };
}

/** The game's GearState.to_dict() layout. */
export function gearToData(gear: Gear) {
  return { owned: [...gear.owned], bait: { ...gear.bait }, rod: gear.rod, bobber: gear.bobber, bait_in_use: gear.baitInUse };
}

/** Adds the starter rod and bobber, forgets ids that no longer exist, and makes sure what is in use
 *  is owned (falling back to the starters, or no bait). */
export function ensureGearStarters(gear: Gear, options: GearOptions): void {
  gear.owned = gear.owned.filter((id) => options.items.has(id) && options.items.get(id)!.kind !== "bait");
  for (const kind of ["rod", "bobber"]) {
    const starter = starterOf(options, kind);
    if (starter && !gear.owned.includes(starter.id)) gear.owned.push(starter.id);
  }
  for (const id of Object.keys(gear.bait)) if (options.items.get(id)?.kind !== "bait") delete gear.bait[id];
  if (!canUse(gear, "rod", gear.rod, options)) gear.rod = starterOf(options, "rod")?.id ?? "";
  if (!canUse(gear, "bobber", gear.bobber, options)) gear.bobber = starterOf(options, "bobber")?.id ?? "";
  if (!canUse(gear, "bait", gear.baitInUse, options)) gear.baitInUse = "";
}

/** Why this item can't be bought, or "" if it can. */
export function buyRefusal(item: GearItem | undefined, money: number, gear: Gear, options: GearOptions): string {
  if (!item || item.starter) return "That item isn't sold here.";
  if (item.kind === "bait") {
    if ((gear.bait[item.id] ?? 0) + item.pack > options.maxBait) return "Your bait box is full.";
  } else if (gear.owned.includes(item.id)) {
    return "You already own that.";
  } else if (item.kind === "bag") {
    const previous = previousBag(options, item);
    if (previous && !gear.owned.includes(previous.id)) return `Buy the ${previous.name.toLowerCase()} first.`;
  }
  if (money < item.price) return `You need ${item.price - money} more coins.`;
  return "";
}

/** True if `itemId` may be used as `kind`: an owned rod or bobber, a bait the player has some of,
 *  or "" for no bait. */
export function canUse(gear: Gear, kind: string, itemId: string, options: GearOptions): boolean {
  if (itemId === "") return kind === "bait";
  const item = options.items.get(itemId);
  if (!item || item.kind !== kind) return false;
  return kind === "bait" ? (gear.bait[itemId] ?? 0) > 0 : gear.owned.includes(itemId);
}

/** The reel fight for a fish, made easier by the rod. */
export function reelChallenge(base: ReelChallenge, rod: GearItem | undefined): ReelChallenge {
  return { ...base, zoneSize: Math.min(base.zoneSize + (rod?.zoneBonus ?? 0), MAX_ZONE), fillPerSecond: base.fillPerSecond * (rod?.reelPower ?? 1) };
}

/** How long the player has to hook a bite, with the bobber's bonus. */
export function hookWindowMs(settings: FishingSettings, bobber: GearItem | undefined): number {
  return settings.reactionWindowMs + (bobber?.hookBonusMs ?? 0);
}

/** The shortest and longest wait for a bite, in seconds, with the bait's speed. */
export function biteDelayRange(settings: FishingSettings, bait: GearItem | undefined): [number, number] {
  const speed = bait?.biteSpeed ?? 1;
  return [settings.biteDelayMin * speed, settings.biteDelayMax * speed];
}

/** Chance weights per rarity, with the bait's bonus on all but common. */
export function rarityWeights(settings: FishingSettings, bait: GearItem | undefined): number[] {
  const bonus = bait?.rarityBonus ?? 1;
  return settings.rarityWeights.map((w, rarity) => w * (rarity === 0 ? 1 : bonus));
}

/** The bag size: the data's starting size or the biggest owned bag upgrade. */
export function bagCapacity(settings: FishingSettings, gear: Gear, options: GearOptions): number {
  let capacity = settings.bagCapacity;
  for (const id of gear.owned) capacity = Math.max(capacity, options.items.get(id)?.capacity ?? 0);
  return capacity;
}

export type { ReelDifficulty };
