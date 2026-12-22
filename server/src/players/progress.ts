// What an online player owns and has earned: their bag, coins and XP, like the game's PlayerState
// and Inventory, plus their character. Saved per player by persistence/progressStore.ts.

import { ACHIEVEMENT_STATS, COSMETIC_SLOTS, type Achievement, type AchievementStat, type FishDef, type Appearance, type CosmeticOptions, type FishingSettings, type Gear, type GearOptions } from "../content/definitions.js";
import { bagCapacity, ensureGearStarters, gearFromData, gearToData } from "../rules/gearRules.js";
import { newlyEarned, type AchievementFacts } from "../rules/achievementRules.js";
import { levelFor } from "../rules/progressionRules.js";

/** One kind of fish in the journal (the game's FishJournal entry). */
export interface JournalEntry {
  count: number;
  heaviest_kg: number;
  /** Unix time, seconds. */
  first_at: number;
}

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
  journal?: unknown;
  ownedProps?: unknown;
  requests?: unknown;
  stats?: unknown;
  achievements?: unknown;
  title?: unknown;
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
  /** Every kind of fish caught so far, by fish id. */
  journal: Record<string, JournalEntry> = {};
  /** Props bought at the General Store. */
  ownedProps: string[] = [];

  /** Daily requests done: the day they were for, and which keepers got their fish. */
  requests: { day: number; done: string[] } = { day: 0, done: [] };

  /** Counters for achievements that nothing else keeps. */
  stats: Partial<Record<AchievementStat, number>> = {};
  /** Achievements earned (ids), and the one whose title is worn ("" = none). */
  achievements: string[] = [];
  title = "";

  constructor(public capacity: number) {}

  /** The keepers whose request was filled on `day` (none yet on a new day). */
  requestsDone(day: number): string[] {
    return this.requests.day === day ? this.requests.done : [];
  }

  markRequestDone(day: number, keeper: string): void {
    this.requests = { day, done: [...this.requestsDone(day), keeper] };
  }

  addStat(stat: AchievementStat, amount = 1): void {
    this.stats[stat] = (this.stats[stat] ?? 0) + amount;
  }

  /** What counts towards achievements (AchievementRules). */
  achievementFacts(cosmetics: CosmeticOptions, settings: FishingSettings): AchievementFacts {
    const bought = this.owned.filter((id) => {
      const item = cosmetics.items.get(id);
      return item !== undefined && !item.starter && !item.reward;
    });
    return { journal: this.journal, stats: this.stats as Record<string, number>, level: levelFor(this.xp, settings), best_skips: this.bestSkips, clothes: bought.length };
  }

  /** Hands out every achievement reached by now, with its reward; returns the new ones. */
  awardAchievements(list: readonly Achievement[], cosmetics: CosmeticOptions, settings: FishingSettings, allFish: readonly FishDef[]): string[] {
    const earned = newlyEarned(list, this.achievementFacts(cosmetics, settings), this.achievements, allFish);
    this.achievements.push(...earned);
    for (const { id, reward } of list) {
      if (reward && this.achievements.includes(id) && !this.owned.includes(reward)) this.owned.push(reward);
    }
    return earned;
  }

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

  /** Records a catch in the journal (also one let go because the bag was full). */
  recordCatch(fishId: string, weightKg: number, at: number): { newSpecies: boolean; newRecord: boolean } {
    const entry = this.journal[fishId];
    if (!entry) {
      this.journal[fishId] = { count: 1, heaviest_kg: weightKg, first_at: at };
      return { newSpecies: true, newRecord: false };
    }
    entry.count += 1;
    if (weightKg > entry.heaviest_kg) {
      entry.heaviest_kg = weightKg;
      return { newSpecies: false, newRecord: true };
    }
    return { newSpecies: false, newRecord: false };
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
      journal: copyJournal(this.journal),
      ownedProps: [...this.ownedProps],
      requests: { day: this.requests.day, done: [...this.requests.done] },
      stats: { ...this.stats }, achievements: [...this.achievements], title: this.title,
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
    if (Array.isArray(saved.ownedProps)) {
      progress.ownedProps = [...new Set(saved.ownedProps.filter((p): p is string => typeof p === "string"))];
    }
    const requests = saved.requests as { day?: unknown; done?: unknown } | null | undefined;
    if (requests && typeof requests === "object") {
      const done = Array.isArray(requests.done) ? requests.done.filter((k): k is string => typeof k === "string") : [];
      progress.requests = { day: count(requests.day), done: [...new Set(done)] };
    }
    if (saved.stats && typeof saved.stats === "object") {
      for (const stat of ACHIEVEMENT_STATS) {
        const value = count((saved.stats as Record<string, unknown>)[stat]);
        if (value > 0) progress.stats[stat] = value;
      }
    }
    if (Array.isArray(saved.achievements)) {
      progress.achievements = [...new Set(saved.achievements.filter((a): a is string => typeof a === "string"))];
    }
    if (typeof saved.title === "string" && progress.achievements.includes(saved.title)) progress.title = saved.title;
    if (saved.journal && typeof saved.journal === "object") {
      for (const [id, e] of Object.entries(saved.journal as Record<string, Partial<JournalEntry>>)) {
        if (!isKnownFish(id) || !e || count(e.count) < 1 || !(typeof e.heaviest_kg === "number" && e.heaviest_kg > 0)) continue;
        progress.journal[id] = { count: count(e.count), heaviest_kg: e.heaviest_kg, first_at: count(e.first_at) };
      }
    } else {
      // A save from before the journal: start it from the fish in the bag.
      for (const f of progress.bag) progress.recordCatch(f.fishId, f.weightKg, f.caughtAt);
    }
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
      journal: copyJournal(this.journal),
      owned_props: [...this.ownedProps],
      requests: { day: this.requests.day, done: [...this.requests.done] },
      stats: { ...this.stats }, achievements: [...this.achievements], title: this.title,
      inventory: {
        capacity: this.capacity,
        next_uid: this.nextUid,
        fish: this.bag.map((f) => ({ uid: f.uid, fish_id: f.fishId, weight_kg: f.weightKg, caught_at: f.caughtAt })),
      },
    };
  }
}

function copyJournal(journal: Record<string, JournalEntry>): Record<string, JournalEntry> {
  return Object.fromEntries(Object.entries(journal).map(([id, e]) => [id, { ...e }]));
}
