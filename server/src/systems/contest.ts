// Fishing contests in one place (data/contests.json): when they run, who caught what, and the prizes.
// The room calls update() every second, landed() for every catch, and pays out what finish() says.
// Contests follow the clock, so every place has one at the same time and a restart doesn't shift them.

import type { ContestSettings } from "../content/definitions.js";

export type ContestPhase = "" | "soon" | "on";
export type ContestKind = "biggest" | "most";

export interface ContestEntry {
  guestId: string;
  name: string;
  /** The heaviest fish in kg (biggest) or how many fish (most). */
  value: number;
  /** The heaviest fish's id (biggest), or "". */
  fish: string;
  /** When they got to this value: the first one there wins a tie. */
  at: number;
}

export interface ContestPayout {
  guestId: string;
  rank: number;
  coins: number;
  win: boolean;
}

/** Someone arriving in an empty place this late doesn't start a contest any more. */
const LEAST_LEFT_MS = 120_000;

export class Contest {
  phase: ContestPhase = "";
  kind: ContestKind = "biggest";
  /** When this phase ends (ms). */
  endsAt = 0;
  private entries = new Map<string, ContestEntry>();

  constructor(private readonly settings: ContestSettings, private readonly locationId: string) {}

  /** Moves on with the clock. Says what just happened: "soon", "on", "over", or "" for nothing. */
  update(now: number): ContestPhase | "over" {
    const every = this.settings.everyMinutes * 60_000;
    const length = this.settings.minutes * 60_000;
    const slot = Math.floor(now / every);
    const start = slot * every;
    if (this.phase === "on") {
      if (now < this.endsAt) return "";
      this.phase = "";
      return "over";
    }
    const left = start + length - now;
    if (left >= Math.min(LEAST_LEFT_MS, length / 2)) return this.begin("on", slot, start + length);
    if (this.phase !== "soon" && start + every - now <= this.settings.announceSeconds * 1000) return this.begin("soon", slot + 1, start + every);
    return "";
  }

  private begin(phase: "soon" | "on", slot: number, endsAt: number): ContestPhase {
    this.phase = phase;
    this.kind = this.settings.kinds[slot % this.settings.kinds.length];
    this.endsAt = endsAt;
    this.entries.clear();
    return phase;
  }

  /** A fish was landed. True if the standings changed. */
  landed(guestId: string, name: string, fish: string, kg: number, now: number): boolean {
    if (this.phase !== "on" || now >= this.endsAt) return false;
    const entry = this.entries.get(guestId);
    if (this.kind === "most") {
      this.entries.set(guestId, { guestId, name, value: (entry?.value ?? 0) + 1, fish: "", at: now });
      return true;
    }
    if (entry && kg <= entry.value) return false;
    this.entries.set(guestId, { guestId, name, value: kg, fish, at: now });
    return true;
  }

  /** Best first. */
  standings(): ContestEntry[] {
    return [...this.entries.values()].sort((a, b) => b.value - a.value || a.at - b.at);
  }

  /** What everyone still here gets, once it's over (`here`: guest ids in the room). People who left
   *  drop out, so everyone behind them moves up. */
  finish(here: ReadonlySet<string>): { standings: ContestEntry[]; payouts: ContestPayout[] } {
    for (const id of [...this.entries.keys()]) if (!here.has(id)) this.entries.delete(id);
    const standings = this.standings();
    const factor = this.settings.coinsFactor[this.locationId] ?? 1;
    const payouts = standings.map((entry, i) => {
      const base = standings.length === 1 ? this.settings.alone : this.settings.prizes[i] ?? this.settings.takingPart;
      return { guestId: entry.guestId, rank: i + 1, coins: Math.round((base * factor) / 5) * 5, win: i === 0 && standings.length > 1 };
    });
    return { standings, payouts };
  }
}
