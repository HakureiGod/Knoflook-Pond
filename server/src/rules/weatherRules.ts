// Which weather it is, mirroring client/core/rules/weather_rules.gd (checked by the shared rule
// vectors): the same seed and world time always give the same weather.

import type { WeatherSettings } from "../content/definitions.js";

const SPELL_MIX = 2654435761; // Knuth's multiplier, spreads neighbouring spells apart

/** The weather at `worldHours` (in-game hours since the clock started, not wrapping at midnight). */
export function weatherAt(seed: number, worldHours: number, settings: WeatherSettings): string {
  return weatherForSpell(seed, Math.max(Math.floor(worldHours / settings.spellHours), 0), settings);
}

/** The weather of spell number `spell` (0, 1, 2, ...) for this seed. */
export function weatherForSpell(seed: number, spell: number, settings: WeatherSettings): string {
  if (settings.states.length === 0) return "clear";
  // Math.imul keeps the low 32 bits of a product, like the game's _mul32.
  const x = mix(((seed >>> 0) ^ (Math.imul(spell, SPELL_MIX) >>> 0)) >>> 0);
  const total = settings.states.reduce((sum, s) => sum + s.weight, 0);
  let pick = (x / 4294967296) * total;
  for (const state of settings.states) {
    pick -= state.weight;
    if (pick < 0) return state.id;
  }
  return settings.states[settings.states.length - 1].id;
}

/** A 32-bit hash that scrambles every bit ("lowbias32"), so neighbouring spells are unrelated. */
function mix(value: number): number {
  let x = value >>> 0;
  x = (x ^ (x >>> 16)) >>> 0;
  x = Math.imul(x, 0x7feb352d) >>> 0;
  x = (x ^ (x >>> 15)) >>> 0;
  x = Math.imul(x, 0x846ca68b) >>> 0;
  x = (x ^ (x >>> 16)) >>> 0;
  return x;
}

export function isRaining(weather: string): boolean {
  return weather === "rain";
}
