class_name Poses
extends RefCounted
## Sitting and emotes: which poses exist and how a character model shows them. Used for our own
## player and for others online (the pose travels as one word in the room state), so both look
## the same. Modelled characters (CharacterBody) move their own arms and legs. The other types are rigid
## shapes, so there a pose moves, tilts and squashes the whole model.

## One-shot emotes play this many seconds, then the player stands normally again.
const ONE_SHOT_SECONDS := {&"wave": 2.2, &"cheer": 2.2}
## Emotes the player can pick (in this order on the emote bar and keys 1 to 4).
const EMOTES: Array[StringName] = [&"wave", &"cheer", &"dance", &"nap"]
const EMOTE_NAMES := {&"wave": "Wave", &"cheer": "Cheer", &"dance": "Dance", &"nap": "Nap"}
## Words in a little bubble above the head while the pose lasts.
const BUBBLES := {&"wave": "Hi!", &"cheer": "Yay!", &"dance": "La la la!", &"nap": "Zzz"}
## Sitting on each kind of seat: [how high the seat is, how far back (+) or forward (-) the
## body sits from where the player stands]. Must match Seat.Kind's names, lower case.
const SEATS := {&"sit_log": [0.36, 0.3], &"sit_bench": [0.44, 0.28], &"sit_edge": [-0.12, -0.3]}
## Every pose a player may have ("" = standing normally). The server accepts only these.
const ALL: Array[StringName] = [&"", &"wave", &"cheer", &"dance", &"nap", &"sit_log", &"sit_bench", &"sit_edge",
	&"play_guitar", &"play_ocarina", &"crouch", &"dash", &"catch"]
## Ways of moving: these poses stay while the player walks (all others end then).
const MOVING: Array[StringName] = [&"crouch", &"dash"]
## Seconds to get down into a crouch or lean into a dash.
const MOVE_IN_SECONDS := 0.1
## Playing an instrument: the pose for each instrument (a prop id), and back.
const PLAYING := {&"guitar": &"play_guitar", &"ocarina": &"play_ocarina"}


static func is_sitting(pose: StringName) -> bool:
	return SEATS.has(pose)


## The instrument (prop id) this pose plays, or &"".
static func instrument_of(pose: StringName) -> StringName:
	for instrument: StringName in PLAYING:
		if PLAYING[instrument] == pose:
			return instrument
	return &""


## Places `model` (a CharacterModel, standing on y = 0 and facing -Z) for `pose`, `time` seconds
## after the pose began.
static func apply(model: Node3D, pose: StringName, time: float) -> void:
	model.position = Vector3.ZERO
	model.rotation = Vector3.ZERO
	model.scale = Vector3.ONE
	InstrumentVisuals.hold(model, instrument_of(pose))
	if model is CharacterModel and (model as CharacterModel).body != null:
		_place_modelled(model, pose, time)
		return
	if SEATS.has(pose):
		var seat: Array = SEATS[pose]
		model.scale = Vector3(1.0, 0.72, 1.0)
		model.position = Vector3(0.0, seat[0], seat[1])
		model.rotation.x = 0.08  # leaning back a little
		return
	match pose:
		&"crouch":
			var down := minf(time / MOVE_IN_SECONDS, 1.0)
			model.scale = Vector3(1.0 + 0.08 * down, 1.0 - 0.36 * down, 1.0 + 0.08 * down)
			model.rotation.x = -0.1 * down
		&"dash":
			model.rotation.x = -0.22 * minf(time / MOVE_IN_SECONDS, 1.0)  # leaning into it
			model.position.y = absf(sin(time * 14.0)) * 0.05
		&"catch":  # showing off a fish: a hop with two quick turns, then proudly holding it up
			var spin := minf(time / CatchShow.SPIN_SECONDS, 1.0)
			model.rotation.y = TAU * 2.0 * (1.0 - pow(1.0 - spin, 2.0))
			model.position.y = sin(spin * PI) * 0.4
			if spin >= 1.0:
				var after := time - CatchShow.SPIN_SECONDS
				var bounce := exp(-after * 6.0) * cos(after * 18.0)  # lands with a squash
				model.scale = Vector3(1.0 + 0.14 * bounce, 1.0 - 0.18 * bounce, 1.0 + 0.14 * bounce)
				model.rotation.x = 0.1 * minf(after / 0.15, 1.0)  # chest out
		&"wave":
			model.rotation.z = sin(time * 11.0) * 0.16
			model.position.y = absf(sin(time * 5.5)) * 0.06
		&"cheer":
			model.position.y = absf(sin(time * 7.0)) * 0.28
			model.scale = Vector3(1.0, 1.0 + 0.06 * sin(time * 14.0), 1.0)
		&"dance":
			model.rotation.y = sin(time * 4.0) * 0.7
			model.rotation.z = sin(time * 4.0 + 1.0) * 0.12
			model.position.y = absf(sin(time * 8.0)) * 0.1
		&"play_guitar":
			model.rotation.z = sin(time * 3.0) * 0.06  # swaying to the music
			model.position.y = absf(sin(time * 3.0)) * 0.02
		&"play_ocarina":
			model.rotation.x = -0.08 + sin(time * 2.0) * 0.04
			model.position.y = absf(sin(time * 2.5)) * 0.025
		&"nap":
			model.rotation.x = PI / 2.0 * 0.95  # lying on its back
			model.position = Vector3(0.0, 0.3, 0.0)
			model.scale = Vector3.ONE * (1.0 + 0.02 * sin(time * 2.0))  # slow breathing


## A modelled character has movements for its arms and legs; this only puts it in the right place.
static func _place_modelled(model: CharacterModel, pose: StringName, time: float) -> void:
	model.body.show_pose(pose)
	if SEATS.has(pose):
		var seat: Array = SEATS[pose]
		model.position = Vector3(0.0, maxf(seat[0], 0.0) - 0.105, maxf(seat[1], -0.12))  # its hips on the seat
	elif pose == &"catch":  # a hop with two quick turns
		var spin := minf(time / CatchShow.SPIN_SECONDS, 1.0)
		model.rotation.y = TAU * 2.0 * (1.0 - pow(1.0 - spin, 2.0))
		model.position.y = sin(spin * PI) * 0.4
	elif pose == &"nap":  # on its back, head and heels on the ground
		model.rotation.x = deg_to_rad(76.0)
		model.position.y = 0.13


## A small floating label for pose bubbles (kept readable at any distance).
static func make_bubble() -> Label3D:
	var label := Label3D.new()
	label.name = "PoseBubble"
	label.font_size = 36
	label.outline_size = 10
	label.modulate = Color("fff6d8")
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0, 2.15, 0)
	label.visible = false
	return label


## Shows the bubble for `pose` (bobbing gently), or hides it.
static func show_bubble(bubble: Label3D, pose: StringName, time: float) -> void:
	var text: String = BUBBLES.get(pose, "")
	bubble.visible = not text.is_empty()
	bubble.text = text
	bubble.position.y = 2.15 + sin(time * 3.0) * 0.04 - (0.9 if pose == &"nap" else 0.0)
