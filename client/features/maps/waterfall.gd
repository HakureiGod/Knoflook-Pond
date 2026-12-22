@tool
class_name Waterfall
extends RefCounted
## Water running down from a point: it follows the slope, falls where it's steep, and ends in the
## first water lower down (or in a hollow). Built by MapObject for "waterfall".

const STEP := 0.5
const LONGEST := 90.0
const ACROSS := 6
const SHADER := preload("res://assets/shaders/flowing_water.gdshader")


## The middle of the stream, from the top down. `way`: which way it starts.
static func path(data: PondMapData, start: Vector2, way: Vector2) -> PackedVector3Array:
	var spots := PackedVector2Array([start])
	var at := start
	var going := way.normalized()
	var half := data.size() / 2.0 - 0.6
	var top := data.height_at(start.x, start.y)
	if data.is_wet(start.x, start.y):
		top = data.water_at(start.x, start.y)
	var end_level := -INF
	var gone := 0.0
	var on_land := 0.0  # since it left its own pond
	while gone < LONGEST:
		var down := Vector2(data.height_at(at.x - 0.6, at.y) - data.height_at(at.x + 0.6, at.y),
			data.height_at(at.x, at.y - 0.6) - data.height_at(at.x, at.y + 0.6)) / 1.2
		if on_land > 1.0 and down.length() > 0.04:  # past the bank: let the slope steer
			going = (going * 0.55 + down.normalized() * minf(down.length() * 2.0, 0.6)).normalized()
		at += going * STEP
		gone += STEP
		if absf(at.x) > half or absf(at.y) > half:
			break
		spots.append(at)
		on_land = on_land + STEP if not data.is_wet(at.x, at.y) else 0.0
		if data.is_wet(at.x, at.y) and data.water_at(at.x, at.y) < top - 0.25:
			end_level = data.water_at(at.x, at.y)
			spots.append(at + going * STEP)  # a little way in
			break
		if on_land > 3.0 and data.height_at(at.x, at.y) > data.height_at(spots[-3].x, spots[-3].y) + 0.5:
			break  # a hollow: it can't go on
	if end_level == -INF:  # it ends on dry land: at the lowest point it got to
		var lowest := 0
		for i: int in spots.size():
			if data.height_at(spots[i].x, spots[i].y) < data.height_at(spots[lowest].x, spots[lowest].y):
				lowest = i
		spots.resize(lowest + 1)
	# The height at each spot: on the ground, and never uphill (from the end back up).
	var result := PackedVector3Array()
	result.resize(spots.size())
	var below := -INF
	for i: int in range(spots.size() - 1, -1, -1):
		var y := data.height_at(spots[i].x, spots[i].y) + 0.07
		if data.is_wet(spots[i].x, spots[i].y):
			y = data.water_at(spots[i].x, spots[i].y) + 0.03
		if end_level > -INF and i >= spots.size() - 2:
			y = end_level + (0.03 if i == spots.size() - 2 else -0.12)
		below = maxf(y, below)
		result[i] = Vector3(spots[i].x, below, spots[i].y)
	for i: int in spots.size():  # it leaves its pond level with the water, then slips over the bank
		if not data.is_wet(spots[i].x, spots[i].y) or i > spots.size() - 3:
			break
		result[i].y = data.water_at(spots[i].x, spots[i].y) + (0.03 if i > 0 else -0.05)
	return result


## Where one that's put down here starts, and which way: at the edge of a high pond if there's one
## close by, pointing to the lowest ground. [spot, way]
static func start(data: PondMapData, spot: Vector2) -> Array:
	var from := spot
	if not data.pond_levels.is_empty():
		var nearest := 3.0
		for i: int in 24:
			for d: float in [0.0, 0.5, 1.0, 1.5, 2.0, 2.5]:
				var near := spot + Vector2.from_angle(TAU * i / 24.0) * d
				if d < nearest and data.water_at(near.x, near.y) > 0.0 and data.above_water(near.x, near.y) < -0.1:
					nearest = d
					from = near
	var best := Vector2.DOWN
	var lowest := INF
	for i: int in 32:
		var way := Vector2.from_angle(TAU * i / 32.0)
		var total := -way.dot(spot - from) * 4.0  # rather out over the bank you clicked
		for d: float in [2.0, 3.0, 4.0, 5.0, 7.0]:
			var there := from + way * d
			total += maxf(data.height_at(there.x, there.y), data.water_at(there.x, there.y))
			if data.is_wet(there.x, there.y) and data.water_at(there.x, there.y) > data.water_at(from.x, from.y) - 0.1:
				total += 3.0  # not across the pond
		if total < lowest:
			lowest = total
			best = way
	return [from, best]


## The land with a gap in the pond's bank for the water to leave through (or as it was: no pond).
static func with_gap(data: PondMapData, from: Vector2, way: Vector2, width: float) -> PackedFloat32Array:
	var result := data.heights.duplicate()
	if not data.is_wet(from.x, from.y) or data.water_at(from.x, from.y) <= 0.0:
		return result
	var level := data.water_at(from.x, from.y)
	var end := from
	for i: int in 16:  # to the far side of the bank
		end = from + way * 0.5 * i
		if i > 2 and data.height_at(end.x, end.y) < level - 0.1 and not data.is_wet(end.x, end.y):
			break
	for row: int in data.corners():
		for col: int in data.corners():
			var spot := data.corner(col, row)
			if Geometry2D.get_closest_point_to_segment(spot, from, end).distance_to(spot) < width / 2.0 + 0.8:
				var i := row * data.corners() + col
				result[i] = minf(result[i], maxf(level + 0.22 + data.water_level, 0.0)) if result[i] > level + data.water_level else result[i]
	return result


## Builds it under `parent`, whose place in the map is `place`.
static func build(parent: Node3D, data: PondMapData, place: Transform3D, width: float) -> void:
	var line := path(data, Vector2(place.origin.x, place.origin.z), Vector2(-place.basis.z.x, -place.basis.z.z))
	if line.size() < 3:
		if Engine.is_editor_hint():
			parent.add_child(MapObject.note("The water can't run down from here"))
		return
	var back := place.affine_inverse()
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var gone := 0.0
	for i: int in line.size():
		var before := line[maxi(i - 1, 0)]
		var after := line[mini(i + 1, line.size() - 1)]
		var along := Vector2(after.x - before.x, after.z - before.z).normalized()
		var side := Vector2(-along.y, along.x)
		if i > 0:
			gone += line[i].distance_to(line[i - 1])
		var steep := clampf((before.y - after.y) / maxf(Vector2(after.x - before.x, after.z - before.z).length(), 0.1) - 0.45, 0.0, 1.0)
		for n: int in ACROSS + 1:
			var off := (float(n) / ACROSS - 0.5) * width
			var x := line[i].x + side.x * off
			var z := line[i].z + side.y * off
			# Over the ground at the sides too, but it doesn't climb the banks far.
			var ground := data.height_at(x, z) + 0.05
			var y := clampf(ground, line[i].y - 0.3, line[i].y + 0.35) if not data.is_wet(x, z) else line[i].y
			points.append(back * Vector3(x, y, z))
			uvs.append(Vector2(off, gone))
			colors.append(Color(steep, 0, 0))
	# Where the ground bends down (the lip of a cliff) it would stick out between two rows: lift those.
	for i: int in line.size() - 1:
		for n: int in ACROSS + 1:
			var from := place * points[i * (ACROSS + 1) + n]
			var to := place * points[(i + 1) * (ACROSS + 1) + n]
			var lift := 0.0
			for t: float in [0.25, 0.5, 0.75]:
				var spot := from.lerp(to, t)
				lift = maxf(lift, minf(data.height_at(spot.x, spot.z) + 0.04 - spot.y, 0.5))
			points[i * (ACROSS + 1) + n].y += lift
			points[(i + 1) * (ACROSS + 1) + n].y += lift
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var row := ACROSS + 1
	for i: int in line.size() - 1:
		for n: int in ACROSS:
			var a := i * row + n
			for index: int in [a, a + row + 1, a + 1, a, a + row, a + row + 1]:
				st.set_uv(uvs[index])
				st.set_color(colors[index])
				st.add_vertex(points[index])
	st.generate_normals()
	var visual := MeshInstance3D.new()
	visual.name = "Stream"
	visual.mesh = st.commit()
	var material := ShaderMaterial.new()
	material.shader = SHADER
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(visual)
	var fall := _steepest_drop(line)
	if fall.y > 1.0:
		_add_spray(parent, back * line[int(fall.x)], width, fall.y)


## [where the biggest drop ends (index), how high it is]. A drop is a run of steep steps.
static func _steepest_drop(line: PackedVector3Array) -> Vector2:
	var best := Vector2.ZERO
	var from := 0
	for i: int in range(1, line.size()):
		var flat := Vector2(line[i].x - line[i - 1].x, line[i].z - line[i - 1].z).length()
		if line[i - 1].y - line[i].y < flat * 0.8:
			from = i
		elif line[from].y - line[i].y > best.y:
			best = Vector2(i, line[from].y - line[i].y)
	return best


## White drops jumping up and the sound of falling water, at the foot of the biggest drop.
static func _add_spray(parent: Node3D, at: Vector3, width: float, drop: float) -> void:
	var drops := CPUParticles3D.new()
	drops.name = "Spray"
	var bit := BoxMesh.new()
	bit.size = Vector3.ONE * 0.11
	bit.material = LowPoly.glow_material(Color(0.92, 0.96, 0.98))
	drops.mesh = bit
	drops.amount = clampi(int(width * 9.0), 8, 40)
	drops.lifetime = 0.7
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drops.emission_box_extents = Vector3(width * 0.45, 0.05, width * 0.45)
	drops.direction = Vector3.UP
	drops.spread = 35.0
	drops.initial_velocity_min = 1.0
	drops.initial_velocity_max = 1.4 + minf(drop, 8.0) * 0.18
	drops.gravity = Vector3(0, -5.0, 0)
	drops.position = at + Vector3(0, 0.05, 0)
	parent.add_child(drops)
	if Engine.is_editor_hint():
		return
	var sound := AudioStreamPlayer3D.new()
	sound.name = "FallingWater"
	var stream: AudioStream = load("res://assets/audio/ambience/water.ogg")
	if stream is AudioStreamOggVorbis:
		stream = stream.duplicate()
		(stream as AudioStreamOggVorbis).loop = true
	sound.stream = stream
	sound.bus = &"Ambience" if AudioServer.get_bus_index(&"Ambience") >= 0 else &"Master"
	sound.unit_size = 3.0 + minf(drop, 8.0) * 0.5
	sound.max_distance = 28.0
	sound.pitch_scale = 0.8
	sound.volume_db = 4.0
	sound.autoplay = true
	sound.position = at
	parent.add_child(sound)
