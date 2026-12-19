class_name SkipMinigame
extends Control
## The stone-skipping minigame: two timing presses with "cast" (F or a left click).
## First a needle swings between 0 and 45 degrees: press when it is near 20 (the green wedge).
## Then a marker slides along a bar: press when it is in the middle. Escape (or a move key) stops.
## The authority turns the two presses into skips (SkipRules); this only measures them.

signal finished(angle: float, power: float)
signal cancelled()

enum Phase { IDLE, ANGLE, POWER }

## Seconds for the needle to swing 0 -> 45 -> 0, and the marker left -> right -> left.
const ANGLE_PERIOD := 1.6
const POWER_PERIOD := 1.2
const GAUGE_RADIUS := 46.0
const BAR_SIZE := Vector2(140, 12)
const SCREEN_OFFSET := Vector2(160, 10)  # beside the character, not over it
const COLOR_PANEL := Color(0.0, 0.0, 0.0, 0.5)
const COLOR_DIM := Color(0.75, 0.8, 0.85, 0.35)
const COLOR_GOOD := Color(0.45, 0.85, 0.45, 0.8)
const COLOR_GREAT := Color(0.75, 1.0, 0.55, 1.0)
const COLOR_NEEDLE := Color(1.0, 0.95, 0.8)

var phase := Phase.IDLE
var angle := 0.0
var power := 0.0
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	set_process(false)


func start() -> void:
	phase = Phase.ANGLE
	_time = randf() * ANGLE_PERIOD  # don't always start at the bottom
	angle = 0.0
	power = 0.0
	visible = true
	set_process(true)
	queue_redraw()


func stop() -> void:
	phase = Phase.IDLE
	visible = false
	set_process(false)


func is_running() -> bool:
	return phase != Phase.IDLE


## A triangle wave from 0 to 1 and back over `period` seconds.
static func sweep(time: float, period: float) -> float:
	var t := fposmod(time / period, 1.0)
	return t * 2.0 if t < 0.5 else 2.0 - t * 2.0


func _process(delta: float) -> void:
	_time += delta
	if phase == Phase.ANGLE:
		angle = sweep(_time, ANGLE_PERIOD) * SkipRules.MAX_ANGLE
	elif phase == Phase.POWER:
		power = sweep(_time, POWER_PERIOD)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not is_running():
		return
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		return  # a finger's pretend mouse click (camera swipes); on touch, the CAST button presses
	if event.is_action_pressed("cast"):
		get_viewport().set_input_as_handled()
		press()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("move_forward") \
			or event.is_action_pressed("move_back") or event.is_action_pressed("move_left") \
			or event.is_action_pressed("move_right"):
		get_viewport().set_input_as_handled()
		stop()
		cancelled.emit()


## The timing press: locks the angle, then the throw.
func press() -> void:
	if phase == Phase.ANGLE:
		phase = Phase.POWER
		_time = 0.0
		Sound.play(&"ui_click", 0.6)
	elif phase == Phase.POWER:
		var chosen_angle := angle
		var chosen_power := power
		stop()
		finished.emit(chosen_angle, chosen_power)


func _draw() -> void:
	if not is_running():
		return
	var center := size / 2.0 + SCREEN_OFFSET
	var panel := Rect2(center - Vector2(90, 66), Vector2(180, 110))
	draw_rect(panel, COLOR_PANEL)
	# The angle gauge: a quarter fan from flat (0) up to 45 degrees, pivot at the lower left.
	var pivot := center + Vector2(-60, -6)
	_draw_wedge(pivot, 0.0, SkipRules.MAX_ANGLE, COLOR_DIM)
	_draw_wedge(pivot, SkipRules.IDEAL_ANGLE - SkipRules.ANGLE_TOLERANCE * 0.4,
		SkipRules.IDEAL_ANGLE + SkipRules.ANGLE_TOLERANCE * 0.4, COLOR_GOOD)
	var great := SkipRules.ANGLE_TOLERANCE * (1.0 - SkipRules.GREAT)
	_draw_wedge(pivot, SkipRules.IDEAL_ANGLE - great, SkipRules.IDEAL_ANGLE + great, COLOR_GREAT)
	var needle := Vector2(cos(deg_to_rad(angle)), -sin(deg_to_rad(angle))) * (GAUGE_RADIUS + 6.0)
	draw_line(pivot, pivot + needle, COLOR_NEEDLE, 2.0 if phase == Phase.ANGLE else 1.0)
	# The throw bar, below.
	var bar := Rect2(Vector2(center.x - BAR_SIZE.x / 2.0, center.y + 10.0), BAR_SIZE)
	draw_rect(bar, COLOR_DIM)
	var good_half := SkipRules.POWER_TOLERANCE * 0.4 * BAR_SIZE.x
	draw_rect(Rect2(bar.position.x + BAR_SIZE.x * SkipRules.IDEAL_POWER - good_half, bar.position.y, good_half * 2.0, BAR_SIZE.y), COLOR_GOOD)
	var great_half := SkipRules.POWER_TOLERANCE * (1.0 - SkipRules.GREAT) * BAR_SIZE.x
	draw_rect(Rect2(bar.position.x + BAR_SIZE.x * SkipRules.IDEAL_POWER - great_half, bar.position.y, great_half * 2.0, BAR_SIZE.y), COLOR_GREAT)
	if phase == Phase.POWER:
		var x := bar.position.x + power * BAR_SIZE.x
		draw_rect(Rect2(x - 2.0, bar.position.y - 4.0, 4.0, BAR_SIZE.y + 8.0), COLOR_NEEDLE)
	var font := ThemeDB.fallback_font
	var hint := "Angle: press at the green" if phase == Phase.ANGLE else "Throw: press at the green"
	draw_string(font, Vector2(panel.position.x + 8.0, panel.end.y - 8.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COLOR_NEEDLE)


func _draw_wedge(pivot: Vector2, from_degrees: float, to_degrees: float, color: Color) -> void:
	var points := PackedVector2Array([pivot])
	var steps := maxi(ceili((to_degrees - from_degrees) / 3.0), 1)
	for i: int in steps + 1:
		var a := deg_to_rad(lerpf(from_degrees, to_degrees, float(i) / steps))
		points.append(pivot + Vector2(cos(a), -sin(a)) * GAUGE_RADIUS)
	draw_colored_polygon(points, color)
