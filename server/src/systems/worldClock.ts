// One time of day and one weather for the whole server, shared by every room (like
// client/core/state/world_clock.gd and WeatherRules in the game).

import { content } from "../content/shared.js";
import { weatherAt } from "../rules/weatherRules.js";

/** Real seconds in one in-game day (24 minutes), same as the game. */
export const DAY_LENGTH_SECONDS = 24 * 60;
const START_HOUR = 9.0;

let startedAt = Date.now();
/** Picked when the server starts, so each run has its own weather. KP_WEATHER_SEED=<number> fixes
 *  it (for testing: the same seed always gives the same weather sequence). */
let weatherSeed = Number(process.env.KP_WEATHER_SEED) > 0 ? Number(process.env.KP_WEATHER_SEED) >>> 0 : 1 + Math.floor(Math.random() * 0x7fffffff);

/** Hours since midnight, 0 to < 24. */
export function timeOfDay(nowMs: number = Date.now()): number {
  const hours = START_HOUR + ((nowMs - startedAt) / 1000) * (24 / DAY_LENGTH_SECONDS);
  return ((hours % 24) + 24) % 24;
}

/** In-game hours since the clock started (counting on past midnight), for the weather. */
export function worldHours(nowMs: number = Date.now()): number {
  return START_HOUR + ((nowMs - startedAt) / 1000) * (24 / DAY_LENGTH_SECONDS);
}

/** The weather now: clear, cloudy, rain or fog. */
export function weatherNow(nowMs: number = Date.now()): string {
  return weatherAt(weatherSeed, worldHours(nowMs), content.weather);
}

/** For tests: use this weather seed. */
export function setWeatherSeed(seed: number): void {
  weatherSeed = seed;
}

/** For tests: make the clock show `hour` at `nowMs`. */
export function setTimeOfDay(hour: number, nowMs: number = Date.now()): void {
  startedAt = nowMs - ((hour - START_HOUR) / (24 / DAY_LENGTH_SECONDS)) * 1000;
}
