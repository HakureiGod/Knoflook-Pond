extends TestCase
## Tests for sound: every sound the game asks for has a file, and ambience loops.

const EFFECTS: Array[StringName] = [&"cast_whoosh", &"bobber_splash", &"bite_plop", &"hook", &"reel_click",
	&"catch", &"catch_lost", &"coins", &"buy", &"level_up", &"step_grass", &"step_wood", &"jump", &"land",
	&"ui_click", &"ui_open", &"chat_pop", &"quack", &"bird_flap", &"skip", &"plunk", &"guitar_note", &"ocarina_note", &"achievement", &"contest"]


func _sound() -> Node:
	return Engine.get_main_loop().root.get_node("Sound")


func test_every_effect_has_a_file() -> void:
	for sound_name: StringName in EFFECTS:
		check(_sound()._find_stream(_sound().SFX_DIR + sound_name) != null, "%s has a file" % sound_name)


func test_ambience_layers_exist_and_loop() -> void:
	for layer: StringName in _sound().AMBIENCE_LAYERS:
		var stream: AudioStream = _sound()._ambience[layer].stream
		check(stream != null, "%s has a file" % layer)
		if stream is AudioStreamOggVorbis:
			check((stream as AudioStreamOggVorbis).loop, "%s loops" % layer)


func test_volumes_stay_between_0_and_1() -> void:
	var before: float = _sound().volumes[&"Effects"]
	_sound().set_volume(&"Effects", 3.0)
	check_equal(_sound().volumes[&"Effects"], 1.0, "clamped")
	_sound().set_volume(&"Effects", before)
