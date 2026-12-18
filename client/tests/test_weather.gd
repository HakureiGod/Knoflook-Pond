extends TestCase
## Tests for weather: picking it, how often each kind comes, and rain fish.


func test_same_seed_same_weather_and_spells_last_their_hours() -> void:
	var settings := ContentDB.weather_settings()
	check_equal(WeatherRules.weather_at(42, 0.0, settings), WeatherRules.weather_at(42, settings.spell_hours - 0.01, settings), "one spell")
	for spell: int in 50:
		check_equal(WeatherRules.weather_at(9, spell * settings.spell_hours + 0.5, settings), WeatherRules.weather_for_spell(9, spell, settings), "spell %d" % spell)


func test_each_weather_comes_about_as_often_as_its_weight() -> void:
	var settings := ContentDB.weather_settings()
	var counts := {}
	var total_weight := 0.0
	for state: Dictionary in settings.states:
		counts[state.id] = 0
		total_weight += state.weight
	var spells := 20000
	for spell: int in spells:
		counts[WeatherRules.weather_for_spell(31337, spell, settings)] += 1
	for state: Dictionary in settings.states:
		var expected: float = state.weight / total_weight
		var got: float = counts[state.id] / float(spells)
		check(absf(got - expected) < 0.02, "%s: %.3f, expected about %.3f" % [state.id, got, expected])


func test_rain_lets_rain_fish_bite() -> void:
	var settings := ContentDB.fishing_settings()
	var dry := CatchRules.eligible_fish(ContentDB.all_fish(), &"quiet_lake", 12.0, false, settings).map(func(f: FishDef) -> StringName: return f.id)
	var wet := CatchRules.eligible_fish(ContentDB.all_fish(), &"quiet_lake", 12.0, true, settings).map(func(f: FishDef) -> StringName: return f.id)
	check(not &"eel" in dry and &"eel" in wet, "eel only in rain at noon")


func test_offline_weather_follows_the_clock() -> void:
	var authority := LocalAuthority.new()
	var settings := ContentDB.weather_settings()
	var changes: Array[StringName] = []
	authority.weather_changed.connect(func(w: StringName) -> void: changes.append(w))
	var expected: Array[StringName] = []
	var last := authority.weather
	for spell: int in range(1, 40):
		authority.clock.total_hours = spell * settings.spell_hours + 0.1
		authority.tick(0.0)
		var now := WeatherRules.weather_for_spell(authority.weather_seed, spell, settings)
		if now != last:
			expected.append(now)
			last = now
	check_equal(changes, expected, "one signal per change")
	check(not changes.is_empty(), "the weather changed at some point")


func test_neighbouring_spells_are_unrelated() -> void:
	# Rain followed by rain should come about as often as 15% × 15% across many seeds.
	var settings := ContentDB.weather_settings()
	var both := 0
	var seeds := 20000
	for seed: int in range(1, seeds + 1):
		if WeatherRules.weather_for_spell(seed, 4, settings) == &"rain" and WeatherRules.weather_for_spell(seed, 5, settings) == &"rain":
			both += 1
	check(absf(both / float(seeds) - 0.0225) < 0.006, "rain twice in a row: %.4f" % (both / float(seeds)))
