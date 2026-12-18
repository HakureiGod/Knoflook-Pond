// How many times a skipped stone bounces: the same as the game's SkipRules
// (client/core/rules/skip_rules.gd), checked by the shared rule vectors.

export const MAX_ANGLE = 45;
export const IDEAL_ANGLE = 20;
export const ANGLE_TOLERANCE = 15;
export const IDEAL_POWER = 0.5;
export const POWER_TOLERANCE = 0.5;
export const BASE_SKIPS = 9;
export const GREAT = 0.85;
export const GREAT_BONUS = 3;

const clamp = (v: number, lo: number, hi: number) => Math.min(Math.max(v, lo), hi);

export function angleQuality(angle: number): number {
  return clamp(1 - Math.abs(angle - IDEAL_ANGLE) / ANGLE_TOLERANCE, 0, 1);
}

export function powerQuality(power: number): number {
  return clamp(1 - Math.abs(power - IDEAL_POWER) / POWER_TOLERANCE, 0, 1);
}

export function isGreat(angle: number, power: number): boolean {
  return angleQuality(angle) >= GREAT && powerQuality(power) >= GREAT;
}

/** The number of skips (0 = plunk). `luck` is -1, 0 or +1 (anything else is clamped). */
export function skipCount(angle: number, power: number, luck: number): number {
  const angleQ = angleQuality(angle);
  if (angleQ <= 0) return 0;
  let count = Math.floor(angleQ * powerQuality(power) * BASE_SKIPS + 0.5);
  if (isGreat(angle, power)) count += GREAT_BONUS;
  return Math.max(count + clamp(Math.trunc(luck), -1, 1), 0);
}
