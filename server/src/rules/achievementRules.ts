// How far a player is with an achievement: the same as the game's AchievementRules
// (client/core/rules/achievement_rules.gd), checked by the shared rule vectors.

import type { Achievement, FishDef } from "../content/definitions.js";

/** What counts towards achievements (PlayerProgress.achievementFacts). */
export interface AchievementFacts {
  journal: Record<string, { count: number; heaviest_kg: number }>;
  stats: Record<string, number>;
  level: number;
  best_skips: number;
  clothes: number;
}

/** How much is needed: the count, or how many kinds of fish there are to find. */
export function target(achievement: Achievement, allFish: readonly FishDef[]): number {
  if (achievement.goal === "fish_in") return allFish.filter((f) => f.locations.includes(achievement.location)).length;
  if (achievement.goal === "fish_all") return allFish.length;
  return achievement.count;
}

/** How much of that the player has (can be more than the target). */
export function progress(achievement: Achievement, facts: AchievementFacts, allFish: readonly FishDef[]): number {
  switch (achievement.goal) {
    case "level": return facts.level;
    case "skips": return facts.best_skips;
    case "clothes": return facts.clothes;
    case "stat": return facts.stats[achievement.stat] ?? 0;
  }
  let result = 0;
  for (const fish of allFish) {
    const entry = facts.journal[fish.id];
    if (!entry) continue;
    if (achievement.goal === "fish_total") result += entry.count;
    else if (achievement.goal === "fish_all") result += 1;
    else if (achievement.goal === "fish_in" && fish.locations.includes(achievement.location)) result += 1;
    else if (achievement.goal === "rarity" && fish.rarity === achievement.rarity) result += entry.count;
    else if (achievement.goal === "heaviest") result = Math.max(result, Math.floor(entry.heaviest_kg));
  }
  return result;
}

/** The ids that are reached now but not in `earned` yet, in display order. */
export function newlyEarned(list: readonly Achievement[], facts: AchievementFacts, earned: readonly string[], allFish: readonly FishDef[]): string[] {
  return list.filter((a) => !earned.includes(a.id) && progress(a, facts, allFish) >= target(a, allFish)).map((a) => a.id);
}
