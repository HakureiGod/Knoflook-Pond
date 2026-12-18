class_name ReelChallenge
extends RefCounted
## What the authority sends when a fish is hooked: how hard the fight is, plus a random seed.
## The same seed and difficulty always make the fish move the same way (see ReelSim), so the
## authority can replay the fight and check the result. Which fish it is stays secret.

## Starting value for ReelSim's random generator (1 to 4294967295).
var seed := 1
## Height of the green zone, as a share of the bar (0 to 1).
var zone_size := 0.3
## Fastest the zone moves, in bar heights per second.
var fish_speed := 0.3
## The fish picks a new place to swim to every so many ticks (60 ticks = 1 second).
var retarget_min_ticks := 60
var retarget_max_ticks := 120
## How fast the catch meter fills while the marker is in the zone, per second.
var fill_per_second := 0.3
## How fast it drains while the marker is outside, per second.
var drain_per_second := 0.2


## Reads one difficulty from data/fishing.json ("reel" section). Problems go into `errors`.
static func from_dict(data: Dictionary, label: String, errors: PackedStringArray) -> ReelChallenge:
	var challenge := ReelChallenge.new()
	challenge.zone_size = float(data.get("zone_size", 0.0))
	challenge.fish_speed = float(data.get("fish_speed", 0.0))
	challenge.retarget_min_ticks = int(data.get("retarget_min_ticks", 0))
	challenge.retarget_max_ticks = int(data.get("retarget_max_ticks", 0))
	challenge.fill_per_second = float(data.get("fill_per_second", 0.0))
	challenge.drain_per_second = float(data.get("drain_per_second", 0.0))
	if challenge.zone_size <= 0.05 or challenge.zone_size >= 0.9:
		errors.append("fishing.json: reel.%s.zone_size must be between 0.05 and 0.9." % label)
	if challenge.fish_speed <= 0.0:
		errors.append("fishing.json: reel.%s.fish_speed must be above 0." % label)
	if challenge.retarget_min_ticks <= 0 or challenge.retarget_max_ticks < challenge.retarget_min_ticks:
		errors.append("fishing.json: reel.%s needs 0 < retarget_min_ticks <= retarget_max_ticks." % label)
	if challenge.fill_per_second <= 0.0 or challenge.drain_per_second <= 0.0:
		errors.append("fishing.json: reel.%s fill and drain must be above 0." % label)
	return challenge


## A challenge as the server sends it in `reel_started` (field names as in server/src/rules/reelSim.ts).
static func from_server(data: Dictionary) -> ReelChallenge:
	var challenge := ReelChallenge.new()
	challenge.seed = maxi(int(data.get("seed", 1)), 1)
	challenge.zone_size = float(data.get("zoneSize", challenge.zone_size))
	challenge.fish_speed = float(data.get("fishSpeed", challenge.fish_speed))
	challenge.retarget_min_ticks = int(data.get("retargetMinTicks", challenge.retarget_min_ticks))
	challenge.retarget_max_ticks = int(data.get("retargetMaxTicks", challenge.retarget_max_ticks))
	challenge.fill_per_second = float(data.get("fillPerSecond", challenge.fill_per_second))
	challenge.drain_per_second = float(data.get("drainPerSecond", challenge.drain_per_second))
	return challenge


## A copy of this difficulty with its own seed (0 is not allowed and becomes 1).
func with_seed(new_seed: int) -> ReelChallenge:
	var copy := ReelChallenge.new()
	copy.seed = maxi(new_seed & 0xFFFFFFFF, 1)
	copy.zone_size = zone_size
	copy.fish_speed = fish_speed
	copy.retarget_min_ticks = retarget_min_ticks
	copy.retarget_max_ticks = retarget_max_ticks
	copy.fill_per_second = fill_per_second
	copy.drain_per_second = drain_per_second
	return copy
