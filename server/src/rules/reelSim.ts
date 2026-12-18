// The reel minigame as a step-by-step simulation, an exact copy of client/core/rules/reel_sim.gd.
// The same challenge and the same presses must give exactly the same fight in both, so keep the
// order of every calculation identical and use only + - * / and comparisons (no Math.sin, no **).
// Pinned test vectors (client/tests/vectors/rule_vectors.json) check that the two agree.

import type { ReelDifficulty } from "../content/definitions.js";

export interface ReelChallenge extends ReelDifficulty {
  /** Starting value for the random generator (1 to 4294967295). */
  seed: number;
}

export const TICKS_PER_SECOND = 60;
export const DT = 1.0 / TICKS_PER_SECOND;
export const MAX_TICKS = 60 * TICKS_PER_SECOND;
const START_PROGRESS = 0.3;
const MARKER_GRAVITY = 1.6;
const MARKER_LIFT = 3.0;
const MARKER_MAX_SPEED = 0.9;
const MARKER_BOUNCE = 0.3;
const ZONE_STEER = 3.0;
const ZONE_EASE = 0.08;
const ZONE_EDGE = 0.04;
const RNG_WARMUP = 8;

/** A difficulty with its own seed (0 is not allowed and becomes 1), like ReelChallenge.with_seed(). */
export function withSeed(difficulty: ReelDifficulty, seed: number): ReelChallenge {
  return { ...difficulty, seed: Math.max(seed >>> 0, 1) };
}

export class ReelSim {
  tick = 0;
  marker = 0.0;
  markerVelocity = 0.0;
  zoneCenter = 0.5;
  zoneVelocity = 0.0;
  progress = START_PROGRESS;
  finished = false;
  landed = false;

  rngState: number;
  private target = 0.5;
  private nextRetargetTick = 0;

  constructor(readonly challenge: ReelChallenge) {
    this.rngState = Math.max(challenge.seed >>> 0, 1);
    for (let i = 0; i < RNG_WARMUP; i++) this.nextRandom();
    this.zoneCenter = 0.5;
    this.target = 0.5;
    this.nextRetargetTick = this.randomTicks();
  }

  /** Advances one tick; `holding` is whether the reel button is held during it. */
  step(holding: boolean): void {
    if (this.finished) return;
    this.moveZone();
    this.moveMarker(holding);
    if (this.isMarkerInZone()) this.progress += this.challenge.fillPerSecond * DT;
    else this.progress -= this.challenge.drainPerSecond * DT;
    this.tick += 1;
    if (this.progress >= 1.0) {
      this.progress = 1.0;
      this.finished = true;
      this.landed = true;
    } else if (this.progress <= 0.0 || this.tick >= MAX_TICKS) {
      this.progress = Math.max(this.progress, 0.0);
      this.finished = true;
      this.landed = false;
    }
  }

  isMarkerInZone(): boolean {
    const half = this.challenge.zoneSize / 2.0;
    return this.marker >= this.zoneCenter - half && this.marker <= this.zoneCenter + half;
  }

  /** Plays a whole fight from the ticks where the button changed (pressed, released, ...).
   *  A list that is not strictly increasing, or has negative ticks, loses straight away. */
  static replay(challenge: ReelChallenge, toggleTicks: readonly number[]): ReelSim {
    const sim = new ReelSim(challenge);
    for (let i = 0; i < toggleTicks.length; i++) {
      if (!Number.isInteger(toggleTicks[i]) || toggleTicks[i] < 0 || (i > 0 && toggleTicks[i] <= toggleTicks[i - 1])) {
        sim.finished = true;
        return sim;
      }
    }
    let holding = false;
    let nextToggle = 0;
    while (!sim.finished) {
      while (nextToggle < toggleTicks.length && toggleTicks[nextToggle] === sim.tick) {
        holding = !holding;
        nextToggle += 1;
      }
      sim.step(holding);
    }
    return sim;
  }

  private moveZone(): void {
    const lowest = this.challenge.zoneSize / 2.0 + ZONE_EDGE;
    const highest = 1.0 - lowest;
    if (this.tick >= this.nextRetargetTick) {
      this.target = lowest + this.randomFloat() * (highest - lowest);
      this.nextRetargetTick = this.tick + this.randomTicks();
    }
    let desired = (this.target - this.zoneCenter) * ZONE_STEER;
    if (desired > this.challenge.fishSpeed) desired = this.challenge.fishSpeed;
    else if (desired < -this.challenge.fishSpeed) desired = -this.challenge.fishSpeed;
    this.zoneVelocity += (desired - this.zoneVelocity) * ZONE_EASE;
    this.zoneCenter += this.zoneVelocity * DT;
    if (this.zoneCenter < lowest) {
      this.zoneCenter = lowest;
      this.zoneVelocity = 0.0;
    } else if (this.zoneCenter > highest) {
      this.zoneCenter = highest;
      this.zoneVelocity = 0.0;
    }
  }

  private moveMarker(holding: boolean): void {
    if (holding) this.markerVelocity += (MARKER_LIFT - MARKER_GRAVITY) * DT;
    else this.markerVelocity -= MARKER_GRAVITY * DT;
    if (this.markerVelocity > MARKER_MAX_SPEED) this.markerVelocity = MARKER_MAX_SPEED;
    else if (this.markerVelocity < -MARKER_MAX_SPEED) this.markerVelocity = -MARKER_MAX_SPEED;
    this.marker += this.markerVelocity * DT;
    if (this.marker < 0.0) {
      this.marker = 0.0;
      this.markerVelocity = -this.markerVelocity * MARKER_BOUNCE;
    } else if (this.marker > 1.0) {
      this.marker = 1.0;
      this.markerVelocity = 0.0;
    }
  }

  /** xorshift32 on unsigned 32-bit numbers (>>> 0 keeps them unsigned in JavaScript). */
  nextRandom(): number {
    let x = this.rngState;
    x = (x ^ (x << 13)) >>> 0;
    x = (x ^ (x >>> 17)) >>> 0;
    x = (x ^ (x << 5)) >>> 0;
    this.rngState = x;
    return x;
  }

  private randomFloat(): number {
    return this.nextRandom() / 4294967296.0;
  }

  private randomTicks(): number {
    const span = this.challenge.retargetMaxTicks - this.challenge.retargetMinTicks + 1;
    return this.challenge.retargetMinTicks + Math.floor(this.randomFloat() * span);
  }
}
