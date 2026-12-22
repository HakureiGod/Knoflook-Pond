class_name InstrumentVisuals
extends RefCounted
## What playing an instrument looks and sounds like: the instrument held by a character, the
## little music notes that float up, and the eight notes of the scale. Used for our own player and
## for others online, so everyone sees and hears the same.

## The notes 1 to 8: a major scale (in semitones above the instrument's lowest note), so any tune
## played on it sounds nice together.
const SCALE: Array[int] = [0, 2, 4, 5, 7, 9, 11, 12]
## The sound for each instrument (assets/audio/sfx), recorded at its lowest note.
const SOUNDS := {&"guitar": &"guitar_note", &"ocarina": &"ocarina_note"}
const NOTE_COLORS: Array[Color] = [Color("ff8a8a"), Color("ffb36b"), Color("ffe36b"), Color("9be37b"),
	Color("6bd6e3"), Color("7b9be3"), Color("b38ae3"), Color("ff8ad0")]


## The playback speed for note `index` (0 to 7).
static func pitch_of(index: int) -> float:
	return pow(2.0, SCALE[clampi(index, 0, SCALE.size() - 1)] / 12.0)


## Plays note `index` of `instrument` at `volume`.
static func play(instrument: StringName, index: int, volume := 1.0) -> void:
	if SOUNDS.has(instrument):
		Sound.play_note(SOUNDS[instrument], pitch_of(index), volume)


## Puts `instrument` in the character's hands (or takes it away with &""). `model` is the
## CharacterModel, standing on y = 0 and facing -Z; the instrument is its child "HeldInstrument".
static func hold(model: Node3D, instrument: StringName) -> void:
	var held := model.get_node_or_null("HeldInstrument") as Node3D
	if held != null and held.get_meta("instrument", &"") == instrument:
		return
	if held != null:
		model.remove_child(held)
		held.queue_free()
	if instrument.is_empty():
		return
	held = Node3D.new()
	held.name = "HeldInstrument"
	held.set_meta("instrument", instrument)
	model.add_child(held)
	match instrument:
		&"guitar": _guitar(held)
		&"ocarina": _ocarina(held)
	if model is CharacterModel and (model as CharacterModel).body != null:  # where its hands are
		held.position = Vector3(0.03, 0.37, -0.24) if instrument == &"guitar" else Vector3(0.0, 0.70, -0.46)


static func _guitar(held: Node3D) -> void:
	held.position = Vector3(0.05, 0.5, -0.36)
	held.rotation = Vector3(0.0, 0.0, 0.95)  # across the body, neck up to the left
	_shape(held, _flat_sphere(0.2, 0.08), Vector3(0.0, -0.1, 0.0), Color("b5763c"))
	_shape(held, _flat_sphere(0.16, 0.08), Vector3(0.0, 0.12, 0.0), Color("b5763c"))
	_shape(held, LowPoly.cylinder(0.05, 0.05, 0.02, 7), Vector3(0.0, 0.02, -0.045), Color("3a2a1e"), Vector3(PI / 2.0, 0.0, 0.0))
	var neck := BoxMesh.new()
	neck.size = Vector3(0.06, 0.5, 0.04)
	_shape(held, neck, Vector3(0.0, 0.45, 0.0), Color("6b4428"))
	var head := BoxMesh.new()
	head.size = Vector3(0.08, 0.1, 0.04)
	_shape(held, head, Vector3(0.0, 0.73, 0.0), Color("3a2a1e"))


static func _ocarina(held: Node3D) -> void:
	held.position = Vector3(0.0, 0.82, -0.36)
	_shape(held, _flat_sphere(0.11, 0.07), Vector3.ZERO, Color("6aa6c9"), Vector3(PI / 2.0, 0.0, 0.0))
	_shape(held, LowPoly.cylinder(0.025, 0.03, 0.08, 6), Vector3(0.0, 0.0, 0.1), Color("6aa6c9"), Vector3(PI / 2.0, 0.0, 0.0))


static func _flat_sphere(radius: float, height: float) -> SphereMesh:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = height
	sphere.radial_segments = 8
	sphere.rings = 3
	return sphere


static func _shape(parent: Node3D, mesh: Mesh, at: Vector3, color: Color, rotation := Vector3.ZERO) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = LowPoly.solid_material(color)
	instance.position = at
	instance.rotation = rotation
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


## A little music note that floats up from `at` and fades (frees itself).
static func float_note(parent: Node, at: Vector3, index: int) -> void:
	var note := FloatingNote.new()
	parent.add_child(note)
	note.global_position = at + Vector3(randf_range(-0.25, 0.25), 0.0, randf_range(-0.25, 0.25))
	note.setup(NOTE_COLORS[clampi(index, 0, NOTE_COLORS.size() - 1)])
