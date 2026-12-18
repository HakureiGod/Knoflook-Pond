// Prices, mirroring client/core/rules/economy_rules.gd.

import type { FishDef, FishingSettings } from "../content/definitions.js";

/** Base price scaled by size within the species (min factor .. max factor); at least 1 coin. */
export function sellPrice(fish: FishDef, weightKg: number, settings: FishingSettings): number {
  const span = fish.weightKgMax - fish.weightKgMin;
  const sizeShare = span <= 0 ? 0.5 : Math.min(Math.max((weightKg - fish.weightKgMin) / span, 0), 1);
  const factor = settings.sellMinFactor + (settings.sellMaxFactor - settings.sellMinFactor) * sizeShare;
  return Math.max(roundHalfAway(fish.basePrice * factor), 1);
}

/** Godot's roundi: halves round away from zero. */
export function roundHalfAway(value: number): number {
  return value < 0 ? -Math.round(-value) : Math.round(value);
}
