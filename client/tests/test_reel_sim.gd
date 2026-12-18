extends TestCase
## Tests for ReelSim, the reel minigame rules. The server's TypeScript copy must pass the same
## cases, especially the pinned random numbers and the pinned replay result.


## A decent player: hold while the marker is heading to end up below the middle of the zone.
static func _play_well(challenge: ReelChallenge) -> ReelSim:
	var sim := ReelSim.new(challenge)
	while not sim.finished:
		sim.step(_wants_hold(sim))
	return sim


## The same "play well" fight, recorded as toggle ticks like the minigame does.
static func _record_good_play(challenge: ReelChallenge) -> PackedInt32Array:
	var sim := ReelSim.new(challenge)
	var holding := false
	var toggles := PackedInt32Array()
	while not sim.finished:
		var wants := _wants_hold(sim)
		if wants != holding:
			holding = wants
			toggles.append(sim.tick)
		sim.step(holding)
	return toggles


static func _wants_hold(sim: ReelSim) -> bool:
	return sim.marker + sim.marker_velocity * 0.15 < sim.zone_center


func _difficulty(rarity: FishDef.Rarity, seed: int) -> ReelChallenge:
	return ContentDB.fishing_settings().reel_for(rarity).with_seed(seed)


func test_random_numbers_are_pinned() -> void:
	# xorshift32 from seed 1. If these change, the server's copy will disagree with the client.
	var sim := ReelSim.new(_difficulty(FishDef.Rarity.COMMON, 1))
	sim._rng_state = 1
	check_equal(sim._next_random(), 270369, "1st number")
	check_equal(sim._next_random(), 67634689, "2nd number")
	check_equal(sim._next_random(), 2647435461, "3rd number")


func test_reel_data_loaded_for_every_rarity() -> void:
	var settings := ContentDB.fishing_settings()
	check_equal(settings.reel_difficulty.size(), FishDef.Rarity.size(), "one difficulty per rarity")
	var common := settings.reel_for(FishDef.Rarity.COMMON)
	var legendary := settings.reel_for(FishDef.Rarity.LEGENDARY)
	check(legendary.zone_size < common.zone_size, "legendary zone is smaller")
	check(legendary.fish_speed > common.fish_speed, "legendary fish is faster")


func test_same_seed_and_presses_give_the_same_fight() -> void:
	var challenge := _difficulty(FishDef.Rarity.RARE, 12345)
	var toggles := PackedInt32Array([10, 40, 70, 95, 130, 170, 200, 260])
	var a := ReelSim.replay(challenge, toggles)
	var b := ReelSim.replay(challenge, toggles)
	check_equal(a.tick, b.tick, "same end tick")
	check_equal(a.landed, b.landed, "same result")
	check_equal(a.zone_center, b.zone_center, "same zone position")


func test_different_seeds_move_the_fish_differently() -> void:
	var a := ReelSim.new(_difficulty(FishDef.Rarity.COMMON, 1))
	var b := ReelSim.new(_difficulty(FishDef.Rarity.COMMON, 2))
	var differs := false
	for i: int in 300:
		a.step(false)
		b.step(false)
		if absf(a.zone_center - b.zone_center) > 0.01:
			differs = true
	check(differs, "zones should follow different paths")


func test_doing_nothing_loses() -> void:
	for seed: int in [1, 7, 99, 4242]:
		var sim := ReelSim.replay(_difficulty(FishDef.Rarity.COMMON, seed), PackedInt32Array())
		check(sim.finished and not sim.landed, "never pressing must lose (seed %d)" % seed)


func test_holding_forever_loses() -> void:
	var sim := ReelSim.replay(_difficulty(FishDef.Rarity.COMMON, 5), PackedInt32Array([0]))
	check(sim.finished and not sim.landed, "holding the whole time must lose")


func test_good_play_lands_every_rarity_in_reasonable_time() -> void:
	for rarity: int in FishDef.Rarity.values():
		var landed := 0
		var longest := 0
		for seed: int in range(1, 21):
			var sim := _play_well(_difficulty(rarity, seed * 7919))
			if sim.landed:
				landed += 1
			longest = maxi(longest, sim.tick)
		check(landed >= 18, "%s: good play should land almost always (%d/20)" % [FishDef.Rarity.keys()[rarity], landed])
		check(longest < 30 * ReelSim.TICKS_PER_SECOND,
			"%s: fights should stay under 30 s (longest %.1f s)" % [FishDef.Rarity.keys()[rarity], longest / 60.0])


func test_replay_matches_the_live_fight() -> void:
	var challenge := _difficulty(FishDef.Rarity.UNCOMMON, 777)
	var live := _play_well(challenge)
	var replayed := ReelSim.replay(challenge, _record_good_play(challenge))
	check_equal(replayed.landed, live.landed, "same result")
	check_equal(replayed.tick, live.tick, "same end tick")


func test_pinned_replay_result() -> void:
	# A fixed fight the server's copy must reproduce exactly.
	var challenge := _difficulty(FishDef.Rarity.COMMON, 2024)
	var sim := ReelSim.replay(challenge, _record_good_play(challenge))
	check(sim.landed, "pinned fight is landed")
	check_equal(sim.tick, 224, "pinned fight ends on tick 224")


func test_tampered_presses_lose() -> void:
	var challenge := _difficulty(FishDef.Rarity.COMMON, 31)
	var good := _record_good_play(challenge)
	check(ReelSim.replay(challenge, good).landed, "the honest fight is landed")
	var swapped := good.duplicate()
	swapped[1] = swapped[0]  # not strictly increasing
	check(not ReelSim.replay(challenge, swapped).landed, "out-of-order presses lose")
	check(not ReelSim.replay(challenge, PackedInt32Array([-5, 10])).landed, "negative ticks lose")
