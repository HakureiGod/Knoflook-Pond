// XP and levels, mirroring client/core/rules/progression_rules.gd (whole numbers only).
// A level is never stored: it is always worked out from the total XP.

import type { FishDef, FishingSettings } from "../content/definitions.js";
import { roundHalfAway } from "./economyRules.js";

export interface LevelInfo {
  level: number;
  into: number;
  needed: number; // 0 at the maximum level
}

/** XP for landing one fish: its rarity's base, plus up to xpSizeBonus extra for a big one. */
export function catchXp(fish: FishDef, weightKg: number, settings: FishingSettings): number {
  const span = fish.weightKgMax - fish.weightKgMin;
  const sizeShare = span <= 0 ? 0.0 : Math.min(Math.max((weightKg - fish.weightKgMin) / span, 0), 1);
  const base = settings.xpPerRarity[fish.rarity];
  return base + roundHalfAway(base * settings.xpSizeBonus * sizeShare);
}

export function xpToNext(level: number, settings: FishingSettings): number {
  return settings.levelBaseXp + settings.levelStepXp * (level - 1);
}

export function levelInfo(totalXp: number, settings: FishingSettings): LevelInfo {
  let level = 1;
  let remaining = Math.max(totalXp, 0);
  while (level < settings.maxLevel) {
    const needed = xpToNext(level, settings);
    if (remaining < needed) return { level, into: remaining, needed };
    remaining -= needed;
    level += 1;
  }
  return { level: settings.maxLevel, into: 0, needed: 0 };
}

export function levelFor(totalXp: number, settings: FishingSettings): number {
  return levelInfo(totalXp, settings).level;
}
