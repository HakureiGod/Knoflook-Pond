extends Node
## Everything you hear: sound effects, background ambience and music, each on its own volume
## channel (bus): Music, Ambience and Effects under Master. Volumes are saved in
## user://settings.cfg.
##
## Sounds are files with fixed names, so a real recording can replace a placeholder file for file:
##   assets/audio/sfx/<name>.wav or .ogg       effects, e.g. Sound.play(&"bobber_splash")
##   assets/audio/ambience/<layer>.ogg or .wav loops: birds, crickets, water, wind, rain
##   assets/music/*.ogg, *.mp3 or *.wav        your tracks, shuffled with a pause between them
## A missing file is simply silent. Every button plays "ui_click" by itself.

const SFX_DIR := "res://assets/audio/sfx/"
const AMBIENCE_DIR := "res://assets/audio/ambience/"
const MUSIC_DIR := "res://assets/music/"
const SETTINGS_PATH := "user://settings.cfg"
const EXTENSIONS: Array[String] = ["ogg", "wav", "mp3"]
const BUSES: Array[StringName] = [&"Music", &"Ambience", &"Effects"]
const AMBIENCE_LAYERS: Array[StringName] = [&"birds", &"crickets", &"water", &"wind", &"rain"]
const DEFAULT_VOLUMES := {&"Master": 0.8, &"Music": 0.5, &"Ambience": 0.7, &"Effects": 0.8}
## Effects that can play at the same time.
const PLAYER_POOL := 12
## Seconds an ambience layer takes to fade to a new level.
const AMBIENCE_FADE := 3.0
## Seconds of quiet between music tracks.
const MUSIC_GAP_MIN := 8.0
const MUSIC_GAP_MAX := 20.0

## Bus name -> volume 0 to 1.
var volumes: Dictionary = DEFAULT_VOLUMES.duplicate()
var _streams: Dictionary = {}  # path stem -> AudioStream or null
var _pool: Array[AudioStreamPlayer] = []
var _next_player := 0
var _ambience: Dictionary = {}  # layer -> AudioStreamPlayer
var _ambience_level: Dictionary = {}  # layer -> current 0..1
var _ambience_target: Dictionary = {}  # layer -> wanted 0..1
var _music: AudioStreamPlayer
var _tracks: Array[String] = []
var _last_track := ""
var _music_wait := 3.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_buses()
	_load_settings()
	for i: int in PLAYER_POOL:
		var player := AudioStreamPlayer.new()
		player.bus = &"Effects"
		add_child(player)
		_pool.append(player)
	for layer: StringName in AMBIENCE_LAYERS:
		var player := AudioStreamPlayer.new()
		player.bus = &"Ambience"
		player.stream = _looping(_find_stream(AMBIENCE_DIR + layer))
		player.volume_db = -80.0
		add_child(player)
		_ambience[layer] = player
		_ambience_level[layer] = 0.0
		_ambience_target[layer] = 0.0
	_music = AudioStreamPlayer.new()
	_music.bus = &"Music"
	add_child(_music)
	_tracks = _find_tracks()
	get_tree().node_added.connect(_on_node_added)


func _process(delta: float) -> void:
	for layer: StringName in _ambience:
		var level: float = move_toward(_ambience_level[layer], _ambience_target[layer], delta / AMBIENCE_FADE)
		_ambience_level[layer] = level
		var player: AudioStreamPlayer = _ambience[layer]
		if player.stream == null:
			continue
		if level > 0.001:
			player.volume_db = linear_to_db(level)
			if not player.playing:
				player.play(randf() * player.stream.get_length())  # each visit starts somewhere else
		elif player.playing:
			player.stop()
	if not _tracks.is_empty() and not _music.playing:
		_music_wait -= delta
		if _music_wait <= 0.0:
			_play_next_track()


## Plays an effect by name, with a slightly different pitch each time so repeats sound natural.
func play(sound_name: StringName, volume := 1.0, pitch_spread := 0.06) -> void:
	var stream := _find_stream(SFX_DIR + sound_name)
	if stream == null or volume <= 0.0:
		return
	var player := _pool[_next_player]
	_next_player = (_next_player + 1) % _pool.size()
	player.stream = stream
	player.volume_db = linear_to_db(volume)
	player.pitch_scale = 1.0 + randf_range(-pitch_spread, pitch_spread)
	player.play()


## Plays an effect at an exact pitch (1 = as recorded, 2 = an octave up): instrument notes.
func play_note(sound_name: StringName, pitch: float, volume := 1.0) -> void:
	var stream := _find_stream(SFX_DIR + sound_name)
	if stream == null or volume <= 0.0:
		return
	var player := _pool[_next_player]
	_next_player = (_next_player + 1) % _pool.size()
	player.stream = stream
	player.volume_db = linear_to_db(volume)
	player.pitch_scale = pitch
	player.play()


## How loud each ambience layer should be (0 to 1); layers not named fade out. They fade there.
func set_ambience(levels: Dictionary) -> void:
	for layer: StringName in AMBIENCE_LAYERS:
		_ambience_target[layer] = clampf(float(levels.get(layer, 0.0)), 0.0, 1.0)


## Sets a channel's volume (0 to 1) right away. Call save_settings() when the player is done.
func set_volume(bus_name: StringName, value: float) -> void:
	volumes[bus_name] = clampf(value, 0.0, 1.0)
	_apply_volume(bus_name)


func save_settings() -> void:
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)  # keep any other settings in the file
	for bus_name: StringName in volumes:
		config.set_value("audio", String(bus_name).to_lower(), volumes[bus_name])
	config.save(SETTINGS_PATH)


## True if there is at least one music track to play.
func has_music() -> bool:
	return not _tracks.is_empty()


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		for bus_name: StringName in volumes:
			volumes[bus_name] = clampf(float(config.get_value("audio", String(bus_name).to_lower(), volumes[bus_name])), 0.0, 1.0)
	for bus_name: StringName in volumes:
		_apply_volume(bus_name)


func _apply_volume(bus_name: StringName) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	var value: float = volumes[bus_name]
	AudioServer.set_bus_mute(index, value <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(value, 0.001)))


## Adds the Music, Ambience and Effects buses under Master (if the project doesn't have them yet).
func _make_buses() -> void:
	for bus_name: StringName in BUSES:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, &"Master")


## The stream at `stem` with any known extension, loaded once; null if there is no such file.
func _find_stream(stem: String) -> AudioStream:
	if _streams.has(stem):
		return _streams[stem]
	var stream: AudioStream = null
	for extension: String in EXTENSIONS:
		var path := "%s.%s" % [stem, extension]
		if ResourceLoader.exists(path):
			stream = load(path) as AudioStream
			break
	_streams[stem] = stream
	return stream


## Makes a stream loop (ambience); works for OGG, MP3 and WAV files.
static func _looping(stream: AudioStream) -> AudioStream:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	return stream


## Music files in assets/music (works in exported games too, where files are renamed).
func _find_tracks() -> Array[String]:
	var tracks: Array[String] = []
	if not DirAccess.dir_exists_absolute(MUSIC_DIR):
		return tracks
	for file: String in ResourceLoader.list_directory(MUSIC_DIR):
		if file.get_extension().to_lower() in EXTENSIONS:
			tracks.append(MUSIC_DIR + file)
	return tracks


func _play_next_track() -> void:
	var choices := _tracks.filter(func(t: String) -> bool: return t != _last_track or _tracks.size() == 1)
	var path: String = choices.pick_random()
	_last_track = path
	var stream := load(path) as AudioStream
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = false
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = false
	_music.stream = stream
	_music.play()
	# The pause before the next track counts down once this one has ended (see _process).
	_music_wait = randf_range(MUSIC_GAP_MIN, MUSIC_GAP_MAX)


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		(node as BaseButton).pressed.connect(play.bind(&"ui_click", 0.7, 0.03))
