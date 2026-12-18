// What an online player owns and has earned: their bag, coins and XP, like the game's PlayerState
// and Inventory. For now it lives only as long as the player is connected; step 5 of Milestone 4
// saves it per player.

export interface CaughtFish {
  uid: number;
  fishId: string;
  weightKg: number;
  /** Unix time, seconds. */
  caughtAt: number;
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
