@tool
extends EditorPlugin
## The Pond Maps editor: a panel in Godot for making Knoflook Pond maps (scenes with a PondMap at the
## top, in res://maps). Brushes work in Godot's own 3D view; every stroke is one undo step.

const MapPanel := preload("res://addons/pond_maps/panel.gd")
const Sculpt := preload("res://addons/pond_maps/sculpt.gd")
const MAPS_DIR := "res://maps"
const TEST_SCENE := "res://features/maps/test_map.tscn"
const TEST_NOTE := "user://test_map.json"

## In the Project > Tools menu: brings the panel to the front (the tabs don't always fit).
const MENU_ITEM := "Show Pond Maps"

var panel: MapPanel
var _dock: EditorDock
var _map: PondMap
## The ring on the ground that shows the brush.
var _ring: MeshInstance3D
## Where the mouse is on the ground (INF: not on it).
var _spot := Vector3.INF
var _stroking := false
var _inverted := false
var _flatten_to := 0.0
## The high pond being dug (not saved until the stroke ends), or null when making one bigger.
var _new_pond: MapObject
var _heights_before := PackedFloat32Array()
var _plants_before := PackedFloat32Array()
var _kinds_before := PackedStringArray()
## Things the eraser has touched: hidden now, taken away when the stroke ends.
var _rubbed_out: Array[MapObject] = []
## The thing about to be put down, under the mouse; while the button is held, dragging turns it.
var _preview: MapObject
var _turning := false
var _pressed_at := Vector2.ZERO


func _enter_tree() -> void:
	panel = MapPanel.new()
	panel.new_map_wanted.connect(make_map)
	panel.open_map_wanted.connect(_open_map)
	panel.test_wanted.connect(test_map)
	panel.water_level_changed.connect(_change_water)
	panel.tool_changed.connect(_on_tool_changed)
	panel.object_setting_changed.connect(_change_setting)
	panel.object_turned.connect(_turn_object)
	panel.object_deleted.connect(_delete_object)
	panel.fish_from_shore_changed.connect(_change_shore_fishing)
	EditorInterface.get_selection().selection_changed.connect(_on_selection_changed)
	_dock = EditorDock.new()
	_dock.title = "Pond Maps"
	_dock.layout_key = "pond_maps"
	_dock.default_slot = EditorDock.DOCK_SLOT_RIGHT_UL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(panel)
	_dock.add_child(scroll)
	add_dock(_dock)
	add_tool_menu_item(MENU_ITEM, _show_panel)
	set_input_event_forwarding_always_enabled()  # the brushes work whatever is selected
	scene_changed.connect(_on_scene_changed)
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(_on_files_changed)
	_list_maps()
	_on_scene_changed(EditorInterface.get_edited_scene_root())
	# In front once Godot has put its panels back where they were.
	get_tree().create_timer(1.5).timeout.connect(_show_panel)


func _exit_tree() -> void:
	EditorInterface.get_selection().selection_changed.disconnect(_on_selection_changed)
	EditorInterface.get_resource_filesystem().filesystem_changed.disconnect(_on_files_changed)
	_drop_ring()
	_drop_preview()
	remove_tool_menu_item(MENU_ITEM)
	remove_dock(_dock)
	_dock.queue_free()


func _show_panel() -> void:
	_dock.make_visible()


func _on_scene_changed(root: Node) -> void:
	_end_stroke()
	_drop_ring()
	_drop_preview()
	_map = root as PondMap
	panel.show_map(_map)
	if _map != null:
		_show_panel()


# --- Maps -------------------------------------------------------------------------------------

func _on_files_changed() -> void:
	_list_maps()
	panel.fill_shelf()


func _list_maps() -> void:
	var paths := []
	if DirAccess.dir_exists_absolute(MAPS_DIR):
		for file: String in DirAccess.get_files_at(MAPS_DIR):
			if file.ends_with(".tscn"):
				paths.append(MAPS_DIR.path_join(file))
	panel.list_maps(paths)


## Makes res://maps/<name>.tscn and opens it.
func make_map(map_name: String, squares: int, start: PondMapData.Start) -> void:
	DirAccess.make_dir_recursive_absolute(MAPS_DIR)
	var base := map_name.to_snake_case().validate_filename().replace(" ", "_")
	if base.is_empty():
		base = "new_map"
	var path := "%s/%s.tscn" % [MAPS_DIR, base]
	var number := 2
	while ResourceLoader.exists(path):  # never write over another map
		path = "%s/%s_%d.tscn" % [MAPS_DIR, base, number]
		number += 1
	var map := PondMap.new()
	map.name = map_name.validate_node_name()
	map.map_name = map_name
	map.data = PondMapData.create(squares, start, randi() % 100000)
	var spawn := Marker3D.new()
	spawn.name = "SpawnPoint"
	spawn.gizmo_extents = 1.0
	var z := map.data.size() * 0.27
	spawn.position = Vector3(0.0, map.data.height_at(0.0, z) + 1.0, z)
	map.add_child(spawn)
	spawn.owner = map
	var scene := PackedScene.new()
	scene.pack(map)
	map.free()
	var error := ResourceSaver.save(scene, path)
	if error != OK:
		push_error("Pond Maps: couldn't save %s (%s)." % [path, error_string(error)])
		return
	EditorInterface.get_resource_filesystem().scan()
	_open_map(path)


func _open_map(path: String) -> void:
	EditorInterface.set_main_screen_editor("3D")
	EditorInterface.open_scene_from_path(path)


## Saves the map and starts the game in it.
func test_map() -> void:
	if _map == null:
		return
	_end_stroke()
	EditorInterface.save_scene()
	var note := FileAccess.open(TEST_NOTE, FileAccess.WRITE)
	note.store_string(JSON.stringify({"scene": _map.scene_file_path, "name": _map.map_name}))
	note.close()
	EditorInterface.play_custom_scene(TEST_SCENE)


func _change_water(level: float) -> void:
	if _map == null or is_equal_approx(level, _map.data.water_level):
		return
	var undo := get_undo_redo()
	undo.create_action("Water level", UndoRedo.MERGE_ENDS, _map)
	undo.add_do_method(_map, "set_water_level", level)
	undo.add_undo_method(_map, "set_water_level", _map.data.water_level)
	undo.add_do_method(panel, "show_map", _map)
	undo.add_undo_method(panel, "show_map", _map)
	undo.commit_action()


# --- Brushes ----------------------------------------------------------------------------------

func _map_ready() -> bool:
	return _map != null and is_instance_valid(_map) and _map.data != null


## A brush is picked: one that shapes the land, scatters plants or rubs things out.
func _brushing() -> bool:
	if not _map_ready():
		return false
	if panel.placing_things:
		return panel.erasing or MapCatalog.PLANTS.has(panel.item)
	return panel.tool != Sculpt.Tool.NONE


func _radius() -> float:
	if not panel.placing_things:
		return panel.radius
	if not panel.erasing and not panel.scatter:
		return 0.6  # one plant
	return panel.scatter_radius


func _on_tool_changed() -> void:
	_end_stroke()
	_drop_preview()
	_update_ring()
	if _map_ready() and panel.placing_things and MapCatalog.OBJECTS.has(panel.item):
		_preview = MapObject.new()
		_preview.name = "Preview"
		_preview.set_meta(&"preview", true)
		_preview.kind = StringName(panel.item)
		_preview.model_path = panel.item_model
		_preview.destination = panel.new_destination
		_preview.visible = false
		_map.add_child(_preview)  # no owner: not saved


func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if not _brushing() and _preview == null:
		return _click_to_select(camera, event)
	var key := event as InputEventKey
	if key != null and key.pressed and key.keycode == KEY_ESCAPE:
		panel.pick_tool(Sculpt.Tool.NONE)
		panel.pick_item("")
		return AFTER_GUI_INPUT_STOP
	if key != null and key.pressed and key.keycode in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT]:
		panel.change_radius(1.0 / 1.2 if key.keycode == KEY_BRACKETLEFT else 1.2)
		_update_ring()
		return AFTER_GUI_INPUT_STOP
	var mouse := event as InputEventMouse
	if mouse == null:
		return AFTER_GUI_INPUT_PASS
	_spot = _map.data.ray_hit(_map.to_local(camera.project_ray_origin(mouse.position)), camera.project_ray_normal(mouse.position), true)
	if _preview != null:
		return _place_with_mouse(event)
	_update_ring()
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			_begin_stroke(button.shift_pressed)
		else:
			_end_stroke()
		return AFTER_GUI_INPUT_STOP
	return AFTER_GUI_INPUT_STOP if _stroking else AFTER_GUI_INPUT_PASS


func _begin_stroke(inverted: bool) -> void:
	if _spot == Vector3.INF:
		return
	_stroking = true
	_inverted = inverted
	_flatten_to = _map.data.height_at(_spot.x, _spot.z)
	if not panel.placing_things and panel.tool == Sculpt.Tool.CLIFF:
		_flatten_to += -panel.cliff_height if inverted else panel.cliff_height
	_heights_before = _map.data.heights.duplicate()
	_plants_before = _map.data.plants.duplicate()
	_kinds_before = _map.data.plant_kinds.duplicate()
	if not panel.placing_things and panel.tool == Sculpt.Tool.HIGH_POND:
		_begin_pond()
	if panel.placing_things and not panel.erasing and not inverted and not panel.scatter:
		var spot := Vector2(_spot.x, _spot.z)
		if _map.data.suits_plant(panel.item, spot):
			_add_plant(spot)
			_map.plants_changed()
		_end_stroke()


## In a high pond: goes on with that one. Elsewhere: a new one, with its water just below the ground.
func _begin_pond() -> void:
	if _map.data.is_wet(_spot.x, _spot.z) and _map.data.water_at(_spot.x, _spot.z) > 0.0:
		_flatten_to = _map.data.water_at(_spot.x, _spot.z)
		return
	_flatten_to = maxf(_spot.y - 0.25, 0.4)
	_new_pond = MapObject.new()
	_new_pond.kind = &"high_pond"
	_new_pond.name = "NewPond"
	_new_pond.set_meta(&"preview", true)
	_new_pond.water_height = _flatten_to + _map.data.water_level
	_new_pond.position = Vector3(_spot.x, _flatten_to, _spot.z)
	_map.add_child(_new_pond)  # no owner: not saved


## While the mouse is down the brush keeps working, also when it isn't moving.
func _process(delta: float) -> void:
	if not _stroking or _spot == Vector3.INF:
		return
	if not _brushing():
		_end_stroke()
		return
	if panel.placing_things:
		if panel.erasing or _inverted:
			_erase()
		else:
			_scatter(delta)
		_update_ring()
		return
	var tool: Sculpt.Tool = panel.tool
	if _inverted and tool in [Sculpt.Tool.RAISE, Sculpt.Tool.LOWER]:
		tool = Sculpt.Tool.LOWER if tool == Sculpt.Tool.RAISE else Sculpt.Tool.RAISE
	var strength := panel.strength
	if tool == Sculpt.Tool.CLIFF:
		strength = 0.0 if _inverted else 1.0
	elif tool == Sculpt.Tool.HIGH_POND:
		_map.refresh_water()  # so it knows what's its own bed
	var changed := Sculpt.stroke(_map.data, tool, Vector2(_spot.x, _spot.z), panel.radius, strength,
		panel.softness, _flatten_to, minf(delta, 0.05))
	_map.land_changed(changed)
	_update_ring()


## The stroke becomes one undo step.
func _end_stroke() -> void:
	if not _stroking:
		return
	_stroking = false
	if not is_instance_valid(_map):
		return
	if _map.data.plants != _plants_before or not _rubbed_out.is_empty():
		_finish_plants()
	var pond: MapObject = null
	if is_instance_valid(_new_pond):
		pond = MapObject.new()
		pond.kind = &"high_pond"
		pond.name = "HighPond"
		pond.water_height = _new_pond.water_height
		pond.position = _new_pond.position
		_map.remove_child(_new_pond)
		_new_pond.queue_free()
	_new_pond = null
	if _map.data.heights == _heights_before and pond == null:
		return
	_map.finish_change()
	var undo := get_undo_redo()
	undo.create_action("Shape the land", UndoRedo.MERGE_DISABLE, _map)
	undo.add_do_method(_map, "set_heights", _map.data.heights.duplicate())
	undo.add_undo_method(_map, "set_heights", _heights_before)
	if pond != null:
		undo.add_do_method(_map, "add_child", pond, true)
		undo.add_do_property(pond, "owner", _map)
		undo.add_do_reference(pond)
		undo.add_undo_method(_map, "remove_child", pond)
	undo.commit_action(pond != null)


# --- Plants -----------------------------------------------------------------------------------

func _add_plant(spot: Vector2) -> void:
	var sizes: Array = MapCatalog.PLANTS[panel.item].sizes
	_map.data.add_plant(panel.item, spot, randf() * TAU, randf_range(sizes[0], sizes[1]))


func _scatter(delta: float) -> void:
	var clear := float(MapCatalog.PLANTS[panel.item].clear) / panel.crowding
	var tries := clampf(pow(panel.scatter_radius / clear, 2.0) * delta * 8.0, 1.0, 25.0)
	var objects := _map.objects()
	var added := false
	for i: int in ceili(tries):
		var spot := Vector2(_spot.x, _spot.z) + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * panel.scatter_radius
		if not _map.data.suits_plant(panel.item, spot) or not _map.data.has_room(panel.item, spot, panel.crowding):
			continue
		if objects.any(func(object: MapObject) -> bool: return _in_room(object, spot)):
			continue
		_add_plant(spot)
		added = true
	if added:
		_map.plants_changed()


## True where a thing needs its space (all along a dock or a fence).
func _in_room(object: MapObject, spot: Vector2) -> bool:
	var room := float(object.info().get("room", 1.0))
	var at := Vector2(object.position.x, object.position.z)
	var along := object.basis.x if object.kind == &"fence" else -object.basis.z
	var way := Vector2(along.x, along.z)
	match object.kind:
		&"fence": return Geometry2D.get_closest_point_to_segment(spot, at - way * object.length / 2.0, at + way * object.length / 2.0).distance_to(spot) < room
		&"dock": return Geometry2D.get_closest_point_to_segment(spot, at - way * MapObject.DOCK_RAMP, at + way * object.length).distance_to(spot) < room
	return at.distance_to(spot) < room


func _erase() -> void:
	var at := Vector2(_spot.x, _spot.z)
	if _map.data.remove_plants(at, _radius()):
		_map.plants_changed()
	for object: MapObject in _map.objects():
		if object.kind != &"high_pond" and object.visible and Vector2(object.position.x, object.position.z).distance_to(at) < _radius():
			object.visible = false
			_rubbed_out.append(object)


## The plants that came or went, and the things rubbed out, become one undo step.
func _finish_plants() -> void:
	var undo := get_undo_redo()
	undo.create_action("Rub out" if panel.erasing or _inverted else "Plant", UndoRedo.MERGE_DISABLE, _map)
	undo.add_do_method(_map, "set_plants", _map.data.plants.duplicate(), _map.data.plant_kinds.duplicate())
	undo.add_undo_method(_map, "set_plants", _plants_before, _kinds_before)
	for object: MapObject in _rubbed_out:
		object.visible = true
		undo.add_do_method(_map, "remove_child", object)
		undo.add_undo_method(_map, "add_child", object, true)
		undo.add_undo_property(object, "owner", _map)
		undo.add_undo_reference(object)
	_rubbed_out.clear()
	undo.commit_action()


# --- Things -----------------------------------------------------------------------------------

func _place_with_mouse(event: InputEvent) -> int:
	var button := event as InputEventMouseButton
	if button != null and button.button_index != MOUSE_BUTTON_LEFT:
		return AFTER_GUI_INPUT_PASS
	if button != null and button.pressed and _spot != Vector3.INF:
		_turning = true
		return AFTER_GUI_INPUT_STOP
	if button != null and not button.pressed and _turning:
		_turning = false
		_put_down()
		return AFTER_GUI_INPUT_STOP
	if _spot == Vector3.INF:
		return AFTER_GUI_INPUT_PASS
	if _turning:
		var way := Vector2(_spot.x - _preview.position.x, _spot.z - _preview.position.z)
		if way.length() > 0.8:
			_preview.rotation.y = atan2(-way.x, -way.y)
		return AFTER_GUI_INPUT_STOP
	_preview.visible = true
	var spot := Vector2(_spot.x, _spot.z)
	if panel.item == "waterfall":
		var begin := Waterfall.start(_map.data, spot)
		var way: Vector2 = begin[1]
		_preview.transform = Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)), Vector3(begin[0].x, _preview.position.y, begin[0].y))
		return AFTER_GUI_INPUT_PASS
	var water := _map.data.water_direction(spot)
	if panel.item == "dock" and water != Vector2.ZERO:  # to the water's edge
		var level := 0.0
		for i: int in 60:
			var ahead := spot + water * 0.5 * i
			if _map.data.is_wet(ahead.x, ahead.y):
				level = _map.data.water_at(ahead.x, ahead.y)
				break
		for i: int in 250:
			if _map.data.height_at(spot.x, spot.y) < level + 0.25:
				break
			spot += water * 0.1
	_preview.position = Vector3(spot.x, 0.0, spot.y)
	if water != Vector2.ZERO:
		_preview.rotation.y = atan2(-water.x, -water.y)
	return AFTER_GUI_INPUT_PASS


## The preview becomes real. Trees and rocks in its way go.
func _put_down() -> void:
	var object := MapObject.new()
	object.kind = _preview.kind
	object.name = str(object.info().get("name", "Thing")).to_pascal_case()
	object.model_path = _preview.model_path
	object.destination = _preview.destination
	object.transform = _preview.transform
	object.width = _preview.width
	var plants := _map.data.plants.duplicate()
	var kinds := _map.data.plant_kinds.duplicate()
	for i: int in range(_map.data.plant_count() - 1, -1, -1):
		if _in_room(object, _map.data.plant_spot(i)):
			for n: int in PondMapData.PLANT_NUMBERS:
				plants.remove_at(i * PondMapData.PLANT_NUMBERS)
	var undo := get_undo_redo()
	undo.create_action("Put down %s" % object.info().get("name", "thing"), UndoRedo.MERGE_DISABLE, _map)
	undo.add_do_method(_map, "add_child", object, true)
	undo.add_do_property(object, "owner", _map)
	undo.add_do_reference(object)
	undo.add_undo_method(_map, "remove_child", object)
	if object.kind == &"waterfall":
		var way := Vector2(-object.basis.z.x, -object.basis.z.z)
		var land := Waterfall.with_gap(_map.data, Vector2(object.position.x, object.position.z), way, object.width)
		if land != _map.data.heights:
			undo.add_do_method(_map, "set_heights", land)
			undo.add_undo_method(_map, "set_heights", _map.data.heights.duplicate())
	if plants != _map.data.plants:
		undo.add_do_method(_map, "set_plants", plants, kinds)
		undo.add_undo_method(_map, "set_plants", _map.data.plants.duplicate(), kinds)
	undo.commit_action()


## Selects the thing under a click (Godot itself doesn't see what a script built). A press that moves
## is left to Godot: that's its arrows being dragged, or a selection box.
func _click_to_select(camera: Camera3D, event: InputEvent) -> int:
	var button := event as InputEventMouseButton
	if button == null or button.button_index != MOUSE_BUTTON_LEFT or not _map_ready():
		return AFTER_GUI_INPUT_PASS
	if button.pressed:
		_pressed_at = button.position
	elif button.position.distance_to(_pressed_at) < 4.0:
		var found := _object_under(camera.project_ray_origin(button.position), camera.project_ray_normal(button.position))
		if found != null:
			_select.call_deferred(found)  # after Godot is done with the same click
	return AFTER_GUI_INPUT_PASS


func _select(object: Node) -> void:
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(object)
	EditorInterface.edit_node(object)
	_show_panel()


## The nearest thing (or the start figure) a ray goes through.
func _object_under(from: Vector3, direction: Vector3) -> Node3D:
	var nearest: Node3D = null
	var closest := INF
	var things: Array[Node3D] = []
	things.assign(_map.objects())
	if _map.has_node("SpawnPoint"):
		things.append(_map.get_node("SpawnPoint"))
	for thing: Node3D in things:
		for node: Node in thing.find_children("*", "MeshInstance3D", true, false):
			var visual := node as MeshInstance3D
			var inside := visual.global_transform.affine_inverse()
			var hit: Variant = visual.get_aabb().grow(0.08).intersects_ray(inside * from, inside.basis * direction)
			if hit != null:
				var distance := from.distance_to(visual.global_transform * (hit as Vector3))
				if distance < closest:
					closest = distance
					nearest = thing
	return nearest


func _drop_preview() -> void:
	if is_instance_valid(_preview):
		_preview.queue_free()
	_preview = null
	_turning = false


func _on_selection_changed() -> void:
	var nodes := EditorInterface.get_selection().get_selected_nodes()
	var object: MapObject = nodes[0] as MapObject if nodes.size() == 1 else null
	panel.show_picked(object)
	if object != null and object.owner == _map and panel.item.is_empty() and panel.tool == Sculpt.Tool.NONE:
		panel.show_tab(true)


func _change_setting(object: MapObject, setting: String, value: Variant) -> void:
	var undo := get_undo_redo()
	undo.create_action("Change %s" % setting, UndoRedo.MERGE_ENDS, _map)
	undo.add_do_property(object, setting, value)
	undo.add_undo_property(object, setting, object.get(setting))
	undo.commit_action()


func _turn_object(object: MapObject, degrees: float) -> void:
	var undo := get_undo_redo()
	undo.create_action("Turn", UndoRedo.MERGE_DISABLE, _map)
	undo.add_do_property(object, "rotation", object.rotation + Vector3(0, deg_to_rad(degrees), 0))
	undo.add_undo_property(object, "rotation", object.rotation)
	undo.commit_action()


func _delete_object(object: MapObject) -> void:
	EditorInterface.get_selection().clear()
	var undo := get_undo_redo()
	undo.create_action("Delete %s" % object.info().get("name", "thing"), UndoRedo.MERGE_DISABLE, _map)
	undo.add_do_method(_map, "remove_child", object)
	undo.add_undo_method(_map, "add_child", object, true)
	undo.add_undo_property(object, "owner", _map)
	undo.add_undo_reference(object)
	undo.commit_action()


func _change_shore_fishing(on: bool) -> void:
	if _map == null:
		return
	var undo := get_undo_redo()
	undo.create_action("Fish from the shore", UndoRedo.MERGE_DISABLE, _map)
	undo.add_do_property(_map, "fish_from_shore", on)
	undo.add_undo_property(_map, "fish_from_shore", not on)
	undo.add_do_method(panel, "show_map", _map)
	undo.add_undo_method(panel, "show_map", _map)
	undo.commit_action()


func _update_ring() -> void:
	if not _brushing() or _spot == Vector3.INF:
		if is_instance_valid(_ring):
			_ring.visible = false
		return
	if not is_instance_valid(_ring):
		_ring = MeshInstance3D.new()
		_ring.name = "BrushRing"
		_ring.mesh = ImmediateMesh.new()
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.vertex_color_use_as_albedo = true
		material.no_depth_test = true
		_ring.material_override = material
		_map.add_child(_ring)  # no owner: not saved
	_ring.visible = true
	var lines := _ring.mesh as ImmediateMesh
	lines.clear_surfaces()
	var radius := _radius()
	var color := Color("ff6a5a") if panel.placing_things and (panel.erasing or _inverted and _stroking) else Color("ffd166")
	for ring: Array in [[radius, color], [0.0 if panel.placing_things else _hard_part(radius), Color("ffffff80")]]:
		if ring[0] < 0.2:
			continue
		lines.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		for i: int in 65:
			var angle := TAU * i / 64.0
			var x := _spot.x + cos(angle) * float(ring[0])
			var z := _spot.z + sin(angle) * float(ring[0])
			lines.surface_set_color(ring[1])
			lines.surface_add_vertex(Vector3(x, maxf(_map.data.height_at(x, z), _map.data.water_at(x, z)) + 0.08, z))
		lines.surface_end()


func _hard_part(radius: float) -> float:
	return 0.0 if panel.tool in [Sculpt.Tool.HIGH_POND, Sculpt.Tool.CLIFF] else radius * (1.0 - panel.softness)


func _drop_ring() -> void:
	if is_instance_valid(_ring):
		_ring.queue_free()
	_ring = null
	_spot = Vector3.INF
