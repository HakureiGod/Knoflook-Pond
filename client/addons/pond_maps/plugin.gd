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
var _heights_before := PackedFloat32Array()


func _enter_tree() -> void:
	panel = MapPanel.new()
	panel.new_map_wanted.connect(make_map)
	panel.open_map_wanted.connect(_open_map)
	panel.test_wanted.connect(test_map)
	panel.water_level_changed.connect(_change_water)
	panel.tool_changed.connect(_update_ring)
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
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(_list_maps)
	_list_maps()
	_on_scene_changed(EditorInterface.get_edited_scene_root())
	# In front once Godot has put its panels back where they were.
	get_tree().create_timer(1.5).timeout.connect(_show_panel)


func _exit_tree() -> void:
	_drop_ring()
	remove_tool_menu_item(MENU_ITEM)
	remove_dock(_dock)
	_dock.queue_free()


func _show_panel() -> void:
	_dock.make_visible()


func _on_scene_changed(root: Node) -> void:
	_end_stroke()
	_drop_ring()
	_map = root as PondMap
	panel.show_map(_map)
	if _map != null:
		_show_panel()


# --- Maps -------------------------------------------------------------------------------------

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

func _brushing() -> bool:
	return _map != null and is_instance_valid(_map) and _map.data != null and panel.tool != Sculpt.Tool.NONE


func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if not _brushing():
		return AFTER_GUI_INPUT_PASS
	var key := event as InputEventKey
	if key != null and key.pressed and key.keycode in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT]:
		panel.change_radius(1.0 / 1.2 if key.keycode == KEY_BRACKETLEFT else 1.2)
		_update_ring()
		return AFTER_GUI_INPUT_STOP
	var mouse := event as InputEventMouse
	if mouse == null:
		return AFTER_GUI_INPUT_PASS
	_spot = _map.data.ray_hit(_map.to_local(camera.project_ray_origin(mouse.position)), camera.project_ray_normal(mouse.position))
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
	_flatten_to = _spot.y
	_heights_before = _map.data.heights.duplicate()


## While the mouse is down the brush keeps working, also when it isn't moving.
func _process(delta: float) -> void:
	if not _stroking or _spot == Vector3.INF:
		return
	if not _brushing():
		_end_stroke()
		return
	var tool: Sculpt.Tool = panel.tool
	if _inverted and tool in [Sculpt.Tool.RAISE, Sculpt.Tool.LOWER]:
		tool = Sculpt.Tool.LOWER if tool == Sculpt.Tool.RAISE else Sculpt.Tool.RAISE
	var changed := Sculpt.stroke(_map.data, tool, Vector2(_spot.x, _spot.z), panel.radius, panel.strength,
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
	_map.finish_change()
	var undo := get_undo_redo()
	undo.create_action("Shape the land", UndoRedo.MERGE_DISABLE, _map)
	undo.add_do_method(_map, "set_heights", _map.data.heights.duplicate())
	undo.add_undo_method(_map, "set_heights", _heights_before)
	undo.commit_action(false)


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
	for ring: Array in [[panel.radius, Color("ffd166")], [panel.radius * (1.0 - panel.softness), Color("ffffff80")]]:
		if ring[0] < 0.2:
			continue
		lines.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		for i: int in 65:
			var angle := TAU * i / 64.0
			var x := _spot.x + cos(angle) * float(ring[0])
			var z := _spot.z + sin(angle) * float(ring[0])
			lines.surface_set_color(ring[1])
			lines.surface_add_vertex(Vector3(x, maxf(_map.data.height_at(x, z), 0.0) + 0.08, z))
		lines.surface_end()


func _drop_ring() -> void:
	if is_instance_valid(_ring):
		_ring.queue_free()
	_ring = null
	_spot = Vector3.INF
