// The record board's memory: every player's name, best stone skip and fish journal, read from the
// saves when the server starts and kept up to date as players save. Built into a board with the
// shared RecordRules (rules/recordRules.ts). Guest ids never leave the server, only names.

import { board, type Board, type RecordEntry } from "../rules/recordRules.js";
import type { SavedPlayer } from "../persistence/progressStore.js";

export class RecordBook {
  private readonly players = new Map<string, RecordEntry>();

  constructor(saved: SavedPlayer[] = []) {
    for (const player of saved) {
      this.update(player.guestId, player.name, player.progress.bestSkips ?? 0, player.progress.journal);
    }
  }

  /** Remembers a player's latest name, best skip and journal. */
  update(guestId: string, name: string, bestSkips: number, journal: unknown): void {
    const clean: RecordEntry["journal"] = {};
    if (journal && typeof journal === "object") {
      for (const [id, e] of Object.entries(journal as Record<string, { count?: unknown; heaviest_kg?: unknown }>)) {
        const count = Number(e?.count);
        const kg = Number(e?.heaviest_kg);
        if (Number.isFinite(count) && count >= 1 && Number.isFinite(kg) && kg > 0) clean[id] = { count: Math.trunc(count), heaviest_kg: kg };
      }
    }
    this.players.set(guestId, { name: String(name), best_skips: Math.max(Math.trunc(Number(bestSkips) || 0), 0), journal: clean });
  }

  get size(): number {
    return this.players.size;
  }

  /** The board as `guestId` sees it (their own rows marked, their places in `me`). */
  boardFor(guestId: string, fishOrder: string[]): Board {
    const ids = [...this.players.keys()];
    return board(ids.map((id) => this.players.get(id)!), fishOrder, ids.indexOf(guestId));
  }
}
