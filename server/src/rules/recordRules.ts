// The record board: the same as the game's RecordRules (client/core/rules/record_rules.gd), checked
// by the shared rule vectors. Who holds the record for each kind of fish, and the top players for
// kinds found, best stone skip and fish caught.

export const TOP = 10;

export interface RecordEntry {
  name: string;
  best_skips: number;
  journal: Record<string, { count: number; heaviest_kg: number }>;
}

export interface BoardRow { name: string; value: number; mine: boolean }
export interface FishRecord { fish: string; kg: number; name: string; mine: boolean }
export interface Rank { rank: number; value: number }
export interface Board {
  fish: FishRecord[];
  kinds: BoardRow[];
  skips: BoardRow[];
  caught: BoardRow[];
  players: number;
  me: { kinds: Rank; skips: Rank; caught: Rank; fish_records: number } | Record<string, never>;
}

interface Row { name: string; value: number; index: number }

const journalOf = (entry: Partial<RecordEntry>) =>
  entry && typeof entry.journal === "object" && entry.journal !== null ? entry.journal : {};

/** The board for `entries`; `me` is the index of the player who asked, or -1. Ties go to the name
 *  that sorts first. A rank of 0 means "not on the board yet". */
export function board(entries: Partial<RecordEntry>[], fishOrder: string[], me: number): Board {
  const kinds: Row[] = [];
  const skips: Row[] = [];
  const caught: Row[] = [];
  entries.forEach((entry, index) => {
    const journal = journalOf(entry);
    let total = 0;
    for (const id of Object.keys(journal)) total += Math.trunc(Number(journal[id]?.count ?? 0));
    const name = String(entry.name ?? "");
    kinds.push({ name, value: Object.keys(journal).length, index });
    skips.push({ name, value: Math.max(Math.trunc(Number(entry.best_skips ?? 0)), 0), index });
    caught.push({ name, value: total, index });
  });
  const fish: FishRecord[] = [];
  let myRecords = 0;
  for (const id of fishOrder) {
    let best = -1;
    let bestKg = 0;
    let bestName = "";
    entries.forEach((entry, index) => {
      const journal = journalOf(entry);
      if (!(id in journal)) return;
      const kg = Number(journal[id]?.heaviest_kg ?? 0);
      const name = String(entry.name ?? "");
      if (!(kg > 0)) return;
      if (best === -1 || kg > bestKg || (kg === bestKg && name < bestName)) {
        best = index;
        bestKg = kg;
        bestName = name;
      }
    });
    if (best !== -1) {
      fish.push({ fish: id, kg: bestKg, name: bestName, mine: best === me });
      if (best === me) myRecords += 1;
    }
  }
  const result: Board = { fish, kinds: top(kinds, me), skips: top(skips, me), caught: top(caught, me), players: entries.length, me: {} };
  if (me >= 0 && me < entries.length) {
    result.me = { kinds: rank(kinds, me), skips: rank(skips, me), caught: rank(caught, me), fish_records: myRecords };
  }
  return result;
}

/** Highest value first; equal values by name, then by who came first in the list. */
function compare(a: Row, b: Row): number {
  if (a.value !== b.value) return b.value - a.value;
  if (a.name !== b.name) return a.name < b.name ? -1 : 1;
  return a.index - b.index;
}

function top(rows: Row[], me: number): BoardRow[] {
  return rows.filter((r) => r.value > 0).sort(compare).slice(0, TOP)
    .map((r) => ({ name: r.name, value: r.value, mine: r.index === me }));
}

function rank(rows: Row[], me: number): Rank {
  const value = rows[me].value;
  if (value <= 0) return { rank: 0, value: 0 };
  return { rank: rows.filter((r) => r.value > value).length + 1, value };
}
