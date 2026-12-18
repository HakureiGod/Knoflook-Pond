// One time of day for the whole server, shared by every room (like client/core/state/world_clock.gd).

/** Real seconds in one in-game day (24 minutes), same as the game. */
export const DAY_LENGTH_SECONDS = 24 * 60;
const START_HOUR = 9.0;

let startedAt = Date.now();

/** Hours since midnight, 0 to < 24. */
export function timeOfDay(nowMs: number = Date.now()): number {
  const hours = START_HOUR + ((nowMs - startedAt) / 1000) * (24 / DAY_LENGTH_SECONDS);
  return ((hours % 24) + 24) % 24;
}

/** For tests: make the clock show `hour` at `nowMs`. */
export function setTimeOfDay(hour: number, nowMs: number = Date.now()): void {
  startedAt = nowMs - ((hour - START_HOUR) / (24 / DAY_LENGTH_SECONDS)) * 1000;
}
