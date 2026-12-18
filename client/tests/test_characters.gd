extends TestCase
## Tests for characters: the data, checking choices, and saving them.


func test_all_eight_types_with_their_colours() -> void:
	var options := ContentDB.character_options()
	check_equal(options.species_ids(), [&"human", &"garlic", &"cat", &"frog", &"fox", &"dog", &"wolf", &"bird"] as Array[StringName], "types")
	for id: StringName in options.species_ids():
		check(options.is_valid(options.suggested(id)), "%s's suggested colours exist" % id)


func test_invalid_choices_are_refused() -> void:
	var options := ContentDB.character_options()
	var bad := options.suggested(&"fox")
	bad.body = 999
	check(not options.is_valid(bad), "a colour outside the palette")
	bad = options.suggested(&"fox")
	bad.species = &"unicorn"
	check(not options.is_valid(bad), "an unknown type")
	check(not options.is_valid(null), "no character")


func test_local_authority_applies_only_valid_characters() -> void:
	var authority := LocalAuthority.new()
	var changes := [0]
	authority.appearance_changed.connect(func() -> void: changes[0] += 1)
	var bad := ContentDB.character_options().suggested(&"frog")
	bad.accent = -1
	authority.request_appearance(bad)
	check(authority.player.appearance == null, "the bad one is ignored")
	var frog := ContentDB.character_options().suggested(&"frog")
	authority.request_appearance(frog)
	check(authority.player.appearance != null and authority.player.appearance.species == &"frog", "the frog is applied")
	frog.species = &"cat"
	check_equal(authority.player.appearance.species, &"frog", "later changes to our copy don't leak in")
	check_equal(changes[0], 1, "one change announced")


func test_character_survives_saving_and_old_saves_have_none() -> void:
	var state := PlayerState.new()
	state.appearance = ContentDB.character_options().suggested(&"bird")
	state.appearance.body = 3
	var loaded := PlayerState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	check(loaded.appearance != null and loaded.appearance.equals(state.appearance), "round trip")
	check(PlayerState.from_dict({}).appearance == null, "an old save has no character yet")
