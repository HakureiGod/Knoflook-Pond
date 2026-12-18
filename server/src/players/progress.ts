// What an online player owns and has earned: their bag, coins and XP, like the game's PlayerState
// and Inventory. Saved per player by persistence/progressStore.ts.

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
}

export class PlayerProgress {
  bag: CaughtFish[] = [];
  nextUid = 1;
  xp = 0;
  money = 0;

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

  toSave(): SavedProgress {
    return { capacity: this.capacity, nextUid: this.nextUid, xp: this.xp, money: this.money, bag: this.bag.map((f) => ({ ...f })) };
  }

  /** Rebuilds progress from a save, skipping broken or duplicate fish. The bag is never smaller
   *  than `minCapacity` (the starting size in the data). */
  static fromSave(saved: Partial<SavedProgress>, minCapacity: number, isKnownFish: (id: string) => boolean): PlayerProgress {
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
    return progress;
  }

  /** The `progress` message: the same layout as the game's PlayerState.to_dict(). */
  toMessage() {
    return {
      money: this.money,
      xp: this.xp,
      inventory: {
        capacity: this.capacity,
        next_uid: this.nextUid,
        fish: this.bag.map((f) => ({ uid: f.uid, fish_id: f.fishId, weight_kg: f.weightKg, caught_at: f.caughtAt })),
      },
    };
  }
}
