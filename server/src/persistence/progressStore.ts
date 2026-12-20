// Where online players' progress is kept between visits. The interface keeps storage swappable
// (SQLite or Supabase later); JsonProgressStore writes one small JSON file per player.

import { existsSync, mkdirSync, readFileSync, readdirSync, renameSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import type { SavedProgress } from "../players/progress.js";

export const SAVE_VERSION = 1;

export interface SavedPlayer {
  version: number;
  guestId: string;
  name: string;
  progress: SavedProgress;
  /** Unix time, milliseconds. */
  savedAt: number;
}

export interface ProgressStore {
  /** The saved player, or null for a new player (or one whose file was unusable). */
  load(guestId: string): SavedPlayer | null;
  save(player: SavedPlayer): void;
  /** Every saved player (for the record board). Unreadable saves are skipped. */
  list(): SavedPlayer[];
}

/** server/saves, next to src/ (git ignores it). KP_SAVE_DIR overrides it. */
export const DEFAULT_SAVE_DIR = process.env.KP_SAVE_DIR ?? resolve(dirname(fileURLToPath(import.meta.url)), "../../saves");

/** One file per player: saves/<guestId>.json. Writes go to a temporary file first, then replace
 *  the save, so a crash mid-write never leaves half a file. */
export class JsonProgressStore implements ProgressStore {
  constructor(readonly dir: string = DEFAULT_SAVE_DIR) {}

  load(guestId: string): SavedPlayer | null {
    const path = this.pathFor(guestId);
    if (!existsSync(path)) return null;
    try {
      const data = JSON.parse(readFileSync(path, "utf8")) as SavedPlayer;
      if (data?.guestId !== guestId || typeof data.progress !== "object" || data.progress === null) throw new Error("not a save for this player");
      if (typeof data.version !== "number" || data.version > SAVE_VERSION) throw new Error(`unknown save version ${data.version}`);
      return data;
    } catch (error) {
      // Keep the damaged file for inspection instead of overwriting it with a fresh start.
      const broken = `${path}.broken-${Date.now()}`;
      renameSync(path, broken);
      console.error(`Save for ${guestId} was unusable (${(error as Error).message}); kept as ${broken}.`);
      return null;
    }
  }

  save(player: SavedPlayer): void {
    if (!/^[0-9a-f]{16}$/.test(player.guestId)) throw new Error(`Refusing to save an odd guest id '${player.guestId}'.`);
    mkdirSync(this.dir, { recursive: true });
    const path = this.pathFor(player.guestId);
    const temp = `${path}.tmp`;
    writeFileSync(temp, JSON.stringify(player, null, 1));
    renameSync(temp, path);
  }

  list(): SavedPlayer[] {
    if (!existsSync(this.dir)) return [];
    const players: SavedPlayer[] = [];
    for (const file of readdirSync(this.dir)) {
      if (!/^[0-9a-f]{16}\.json$/.test(file)) continue;
      try {
        const data = JSON.parse(readFileSync(join(this.dir, file), "utf8")) as SavedPlayer;
        if (typeof data?.guestId === "string" && typeof data.progress === "object" && data.progress !== null) players.push(data);
      } catch {
        // load() deals with a damaged save when that player comes back.
      }
    }
    return players;
  }

  private pathFor(guestId: string): string {
    return join(this.dir, `${guestId}.json`);
  }
}
