// What an online player owns and has earned: their bag, coins and XP, like the game's PlayerState
// and Inventory, plus their character. Saved per player by persistence/progressStore.ts.

import { COSMETIC_SLOTS, type Appearance, type CosmeticOptions, type FishingSettings, type Gear, type GearOptions } from "../content/definitions.js";
import { bagCapacity, ensureGearStarters, gearFromData, gearToData } from "../rules/gearRules.js";

export interface CaughtFish {
  uid: number;
  fishId: string;
  weightKg: number;
  /** Unix time, seconds. */
  caughtAt: number;
}

/** The saved form of PlayerProgress. */
export interface SavedProgress {
  capacity: number;
  nextUid: number;
  xp: number;
  money: number;
  bag: CaughtFish[];
  appearance?: Appearance | null;
  owned?: string[];
  gear?: unknown;
  bestSkips?: number;
}

export class PlayerProgress {
  bag: CaughtFish[] = [];
  nextUid = 1;
  xp = 0;
  money = 0;
  /** The player's character; null until they make one (the game then opens the creator). */
  appearance: Appearance | null = null;
  /** Cosmetic item ids the player owns (starter items included, see ensureStarters). */
  owned: string[] = [];
  /** Fishing gear owned and in use (rods, bobbers, bait, bag upgrades). */
  gear: Gear = { owned: [], bait: {}, rod: "", bobber: "", baitInUse: "" };
  /** Most skips of a skipped stone so far. */
  bestSkips = 0;

  constructor(public capacity: number) {}

  isFull(): boolean {
    return this.bag.length >= this.capacity;
  }

  /** Adds a fish and returns it, or null if the bag is full. */
  addFish(fishId: string, weightKg: number, caughtAt: number): CaughtFish | null {
    if (this.isFull()) return null;
    const fish: CaughtFish = { uid: this.nextUid++, fishId, weightKg, caughtAt };
    this.bag.push(fish);
    return fish;
  }

  /** Removes the fish with these uids; returns the ones actually removed. */
  removeFish(uids: readonly number[]): CaughtFish[] {
    const wanted = new Set(uids);
    const removed = this.bag.filter((f) => wanted.has(f.uid));
    this.bag = this.bag.filter((f) => !wanted.has(f.uid));
    return removed;
  }

  /** Adds the starter items, forgets owned ids that no longer exist, and takes off anything worn
   *  that isn't owned. */
  ensureStarters(cosmetics: CosmeticOptions): void {
    this.owned = this.owned.filter((id) => cosmetics.items.has(id));
    for (const id of cosmetics.starterIds) if (!this.owned.includes(id)) this.owned.push(id);
    if (this.appearance) for (const slot of COSMETIC_SLOTS) if (!this.owned.includes(this.appearance[slot])) this.appearance[slot] = "";
  }

  /** Adds the starter rod and bobber, checks what is in use, and sizes the bag for owned upgrades. */
  ensureGear(options: GearOptions, settings: FishingSettings): void {
    ensureGearStarters(this.gear, options);
    this.capacity = Math.max(this.capacity, bagCapacity(settings, this.gear, options));
  }

  toSave(): SavedProgress {
    return {
      capacity: this.capacity, nextUid: this.nextUid, xp: this.xp, money: this.money, bag: this.bag.map((f) => ({ ...f })),
      appearance: this.appearance ? { ...this.appearance } : null,
      owned: [...this.owned],
      gear: gearToData(this.gear),
      bestSkips: this.bestSkips,
    };
  }

  /** Rebuilds progress from a save, skipping broken or duplicate fish. The bag is never smaller
   *  than `minCapacity` (the starting size in the data). */
  static fromSave(saved: Partial<SavedProgress>, minCapacity: number, isKnownFish: (id: string) => boolean,
    checkAppearance: (value: unknown) => Appearance | null = () => null): PlayerProgress {
    const count = (v: unknown) => (typeof v === "number" && Number.isFinite(v) ? Math.max(Math.floor(v), 0) : 0);
    const progress = new PlayerProgress(Math.max(count(saved.capacity), minCapacity));
    progress.xp = count(saved.xp);
    progress.money = count(saved.money);
    const seen = new Set<number>();
    for (const f of Array.isArray(saved.bag) ? saved.bag : []) {
      const uid = count(f?.uid);
      if (uid <= 0 || seen.has(uid) || typeof f.fishId !== "string" || !isKnownFish(f.fishId) || !(f.weightKg > 0)) continue;
      seen.add(uid);
      progress.bag.push({ uid, fishId: f.fishId, weightKg: f.weightKg, caughtAt: count(f.caughtAt) });
    }
    progress.nextUid = Math.max(count(saved.nextUid), Math.max(0, ...seen) + 1, 1);
    progress.appearance = saved.appearance ? checkAppearance(saved.appearance) : null;
    progress.gear = gearFromData(saved.gear);
    progress.bestSkips = count(saved.bestSkips);
    for (const id of Array.isArray(saved.owned) ? saved.owned : []) {
      if (typeof id === "string" && !progress.owned.includes(id)) progress.owned.push(id);
    }
    return progress;
  }

  /** The `progress` message: the same layout as the game's PlayerState.to_dict(). */
  toMessage() {
    return {
      money: this.money,
      xp: this.xp,
      appearance: this.appearance,
      owned_cosmetics: [...this.owned],
      gear: gearToData(this.gear),
      best_skips: this.bestSkips,
      inventory: {
        capacity: this.capacity,
        next_uid: this.nextUid,
        fish: this.bag.map((f) => ({ uid: f.uid, fish_id: f.fishId, weight_kg: f.weightKg, caught_at: f.caughtAt })),
      },
    };
  }
}
