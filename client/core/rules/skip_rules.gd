class_name SkipRules
extends RefCounted
## How many times a skipped stone bounces, in pure functions. The same presses and luck always give
## the same count, here and on the server (server/src/rules/skipRules.ts, checked by the shared rule
## vectors). Offline the game rolls the luck; online the server does.
##
## Two presses decide the throw: the angle (a needle swinging between 0 and 45 degrees, best at 20)
## and the throw (a marker sliding along a bar, best in the middle). Both close to perfect earns a
## bonus; luck adds -1, 0 or +1. A very steep or very flat angle just goes "plunk".

const MAX_ANGLE := 45.0
const IDEAL_ANGLE := 20.0
## Degrees away from the ideal where the angle is worth nothing (5 or 35 degrees: plunk).
const ANGLE_TOLERANCE := 15.0
const IDEAL_POWER := 0.5
const POWER_TOLERANCE := 0.5
## Skips for a perfect throw before the bonus and luck.
const BASE_SKIPS := 9
## Both presses at least this good (0..1) earn the bonus.
const GREAT := 0.85
const GREAT_BONUS := 3


## How good the angle press was, 0 (useless) to 1 (perfect).
static func angle_quality(angle: float) -> float:
	return clampf(1.0 - absf(angle - IDEAL_ANGLE) / ANGLE_TOLERANCE, 0.0, 1.0)


## How good the throw press was, 0 to 1 (`power` is the marker's place on the bar, 0 to 1).
static func power_quality(power: float) -> float:
	return clampf(1.0 - absf(power - IDEAL_POWER) / POWER_TOLERANCE, 0.0, 1.0)


## True when both presses earn the bonus.
static func is_great(angle: float, power: float) -> bool:
	return angle_quality(angle) >= GREAT and power_quality(power) >= GREAT


## The number of skips (0 = plunk). `luck` is -1, 0 or +1 (anything else is clamped).
static func skips(angle: float, power: float, luck: int) -> int:
	var angle_q := angle_quality(angle)
	if angle_q <= 0.0:
		return 0
	var count := floori(angle_q * power_quality(power) * BASE_SKIPS + 0.5)
	if is_great(angle, power):
		count += GREAT_BONUS
	return maxi(count + clampi(luck, -1, 1), 0)
