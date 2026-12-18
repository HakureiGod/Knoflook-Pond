extends Control
## Milestone 0 phone test: the test pond through the PixelViewport, with live performance numbers.
## Throwaway: this folder is deleted after Milestone 0.

const BOOT_SCENE := "res://features/menus/boot.tscn"
## How long the "worst frame" number covers, in seconds.
const WORST_FRAME_WINDOW := 5.0

@onready var _pixels: PixelViewport = %PixelViewport
@onready var _stats: Label = %Stats
@onready var _scale_button: Button = %ScaleButton
@onready var _shadows_button: Button = %ShadowsButton
@onready var _back_button: Button = %BackButton

var _pond: TestPond
var _window_worst_fps := INF
var _window_time := 0.0
var _shown_worst_fps := 0.0


func _ready() -> void:
	_pond = TestPond.new()
	_pixels.add_world(_pond)
	_scale_button.pressed.connect(_on_scale_pressed)
	_shadows_button.pressed.connect(_on_shadows_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_update_buttons()


func _process(delta: float) -> void:
	_window_worst_fps = minf(_window_worst_fps, 1.0 / maxf(delta, 0.0001))
	_window_time += delta
	if _window_time >= WORST_FRAME_WINDOW:
		_shown_worst_fps = _window_worst_fps
		_window_worst_fps = INF
		_window_time = 0.0

	var internal := _pixels.internal_size()
	var screen := DisplayServer.window_get_size()
	var draw_calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var triangles := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	_stats.text = "\n".join([
		"FPS %d   (worst frame, last 5 s: %s)" % [
			Engine.get_frames_per_second(),
			"measuring" if _shown_worst_fps == 0.0 else str(int(_shown_worst_fps))],
		"Draw calls %d   Triangles %.1fk" % [draw_calls, triangles / 1000.0],
		"Game pixels %d x %d   Screen %d x %d" % [internal.x, internal.y, screen.x, screen.y],
	])


func _on_scale_pressed() -> void:
	_pixels.cycle_pixel_scale()
	_update_buttons()


func _on_shadows_pressed() -> void:
	_pond.set_shadows(not _pond.shadows_enabled())
	_update_buttons()


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(BOOT_SCENE)


func _update_buttons() -> void:
	_scale_button.text = "Pixel size %dx" % _pixels.pixel_scale
	_shadows_button.text = "Shadows %s" % ("on" if _pond.shadows_enabled() else "off")
