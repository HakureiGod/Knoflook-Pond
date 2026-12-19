extends TestCase
## Tests for instruments: the scale, holding one, and that they're played, not put down.


func test_the_scale() -> void:
	check_near(InstrumentVisuals.pitch_of(0), 1.0, 0.0001, "note 1 is as recorded")
	check_near(InstrumentVisuals.pitch_of(7), 2.0, 0.0001, "note 8 is an octave up")
	check_near(InstrumentVisuals.pitch_of(4), pow(2.0, 7.0 / 12.0), 0.0001, "note 5 is a fifth up")
	for i: int in 7:
		check(InstrumentVisuals.pitch_of(i + 1) > InstrumentVisuals.pitch_of(i), "each note is higher than the last")


func test_instruments_in_the_shop() -> void:
	var catalog := ContentDB.prop_catalog()
	for id: StringName in [&"guitar", &"ocarina"]:
		check(catalog.item(id).instrument, "%s is an instrument" % id)
		check(Poses.PLAYING.has(id) and Poses.PLAYING[id] in Poses.ALL, "%s has a pose" % id)
		check_equal(Poses.instrument_of(Poses.PLAYING[id]), id, "and back")
	check(not catalog.item(&"campfire").instrument, "a campfire isn't")


func test_holding_an_instrument() -> void:
	var model := Node3D.new()
	Poses.apply(model, &"play_guitar", 0.5)
	var held := model.get_node_or_null("HeldInstrument")
	check(held != null and held.get_meta("instrument") == &"guitar", "the guitar is in hand")
	Poses.apply(model, &"play_guitar", 0.6)
	check_equal(model.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("HeldInstrument")).size(), 1, "only one")
	Poses.apply(model, &"", 0.0)
	await_free(model)


func await_free(model: Node3D) -> void:
	for child: Node in model.get_children():
		check(child.is_queued_for_deletion() or child.name != "HeldInstrument", "put away when standing")
	model.free()


func test_instruments_are_played_not_put_down() -> void:
	var authority := LocalAuthority.new()
	authority.location_id = &"forest_pond"
	authority.player.money = 1000
	authority.request_buy(&"guitar")
	check(&"guitar" in authority.player.owned_props, "bought a guitar")
	var refused: Array[String] = []
	authority.prop_refused.connect(func(reason: String) -> void: refused.append(reason))
	authority.request_place_prop(&"guitar", 0.0, 15.5, 0.0, Vector3(0.0, 0.0, 14.0))
	check_equal(refused, ["Play it instead (Props > Play)."], "refused")
	check(authority.placed_props.is_empty(), "nothing put down")
