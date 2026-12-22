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


func test_hair_and_clothes() -> void:
	var options := ContentDB.character_options()
	var human := options.suggested(&"human")
	check(options.is_dressed(&"human") and not options.is_dressed(&"cat"), "only the human for now")
	human.hair = &"bun"
	human.shirt = 3
	human.trousers = 5
	check(options.is_valid(human) and human.duplicate_appearance().equals(human), "chosen and kept")
	human.hair = &"antlers"
	check(not options.is_valid(human), "an unknown hairstyle")
	var old := Appearance.from_dict({"species": "human", "body": 0, "accent": 3})
	check(options.is_valid(old) and old.hair == &"short" and old.trousers == 1, "characters from before keep their short hair")


func test_the_modelled_human() -> void:
	var options := ContentDB.character_options()
	for style: Dictionary in options.hair_styles:
		var look := options.suggested(&"human")
		look.hair = style.id
		var model := CharacterModel.create(look)
		var hair := model.find_children("Hair_*", "MeshInstance3D", true, false)
		check_equal(hair.size(), 0 if style.id == &"bald" else 2, "%s: sides and top" % style.name)
		look.hat = &"beanie"
		model.free()
		model = CharacterModel.create(look)
		hair = model.find_children("Hair_*", "MeshInstance3D", true, false)
		check_equal(hair.size(), 0 if style.id == &"bald" else 1, "%s: no top under a beanie" % style.name)
		model.free()
	for item: Dictionary in ContentDB.cosmetic_options().items:
		var look := options.suggested(&"human")
		look.set_worn(item.slot, item.id)
		var bare := CharacterModel.create(options.suggested(&"human"))
		var dressed := CharacterModel.create(look)
		check(dressed.body.on_head.get_child_count() + dressed.body.on_torso.get_child_count()
			> bare.body.on_head.get_child_count() + bare.body.on_torso.get_child_count() - 1, "%s goes on" % item.name)
		check_equal(dressed.get_child_count(), 1, "%s follows the skeleton" % item.name)
		bare.free()
		dressed.free()


func test_the_human_has_a_movement_for_everything() -> void:
	var model := CharacterModel.create(ContentDB.character_options().suggested(&"human"))
	var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	for pose: StringName in Poses.ALL:
		Poses.apply(model, pose, 0.5)
		check(player.has_animation(model.body.clip()), "%s has one" % pose)
		check(model.body.clip() != &"idle" or pose in [&"", &"dash"], "%s has its own" % pose)
	Poses.apply(model, &"", 0.0)
	model.body.set_motion(Player.WALK_SPEED, 0.0, false, false)
	Poses.apply(model, &"", 0.0)
	check_equal(model.body.clip(), &"walk", "walks")
	model.body.set_motion(Player.DASH_SPEED, 0.0, false, false)
	Poses.apply(model, &"dash", 0.0)
	check_equal(model.body.clip(), &"run", "runs")
	model.body.set_motion(0.0, 5.0, true, false)
	model.body._process(0.3)
	Poses.apply(model, &"", 0.0)
	check_equal(model.body.clip(), &"jump", "jumps")
	model.body.set_motion(0.0, 0.0, false, false)
	Poses.apply(model, &"", 0.0)
	check_equal(model.body.clip(), &"land", "lands")
	model.body._process(1.0)
	model.body.set_motion(0.0, 0.0, false, true)
	Poses.apply(model, &"", 0.0)
	check_equal(model.body.clip(), &"fish", "holds a rod")
	model.free()
