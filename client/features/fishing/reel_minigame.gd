class_name ReelMinigame
extends Control
## The reel minigame on screen: a tall bar with the fish's green zone, the player's marker,
## and the catch meter beside it.
##
## It runs a ReelSim live, 60 ticks per second, reading whether "cast" is held each tick, and
## records the ticks where that changed. When the fight ends it reports them (finished) for the
## authority to replay. It never decides the catch itself.

## The fight is over on this device; pass the summary to the authority.
signal finished(summary: ReelSummary)

const BAR_SIZE := Vector2(30.0, 230.0)
const METER_WIDTH := 10.0
const GAP := 6.0
const BORDER := 3.0
## Where the bar sits, relative to the middle of the screen (right of the player).
const SCREEN_OFFSET := Vector2(190.0, -40.0)

const COLOR_BORDER := Color("2a1d0e")
const COLOR_WATER := Color("27465a")
const COLOR_ZONE := Color("7fc96b")
const COLOR_ZONE_ACTIVE := Color("b6ec8f")
const COLOR_MARKER := Color("f2ede0")
const COLOR_METER := Color("ffd166")
const COLOR_METER_LOW := Color("e0664f")

var _sim: ReelSim
var _holding := false
## Seconds until the next reel click while the button is held.
var _click_timer := 0.0
const CLICK_INTERVAL := 0.09
var _toggle_ticks := PackedInt32Array()
var _time_banked := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	set_process(false)


## Starts a fight. Whether "cast" is held right now counts from the first tick.
func start(challenge: ReelChallenge) -> void:
	_sim = ReelSim.new(challenge)
	_holding = false
	_toggle_ticks = PackedInt32Array()
	_time_banked = 0.0
	visible = true
	set_process(true)
	queue_redraw()


## Hides the bar (after the authority's decision, or if fishing is cancelled).
func stop() -> void:
	_sim = null
	visible = false
	set_process(false)


func is_running() -> bool:
	return _sim != null and not _sim.finished


func _process(delta: float) -> void:
	if not is_running():
		return
	_time_banked += delta
	while _time_banked >= ReelSim.DT and not _sim.finished:
		_time_banked -= ReelSim.DT
		var held := Input.is_action_pressed("cast")
		if held != _holding:
			_holding = held
			_toggle_ticks.append(_sim.tick)
		_sim.step(_holding)
	if _holding:  # the reel turning
		_click_timer -= delta
		if _click_timer <= 0.0:
			_click_timer = CLICK_INTERVAL
			Sound.play(&"reel_click", 0.5, 0.1)
	queue_redraw()
	if _sim.finished:
		var summary := ReelSummary.new()
		summary.toggle_ticks = _toggle_ticks
		summary.end_tick = _sim.tick
		set_process(false)
		finished.emit(summary)


func _draw() -> void:
	if _sim == null:
		return
	var origin := size / 2.0 + SCREEN_OFFSET - BAR_SIZE / 2.0
	var bar := Rect2(origin, BAR_SIZE)
	# Border and water
	draw_rect(bar.grow(BORDER), COLOR_BORDER)
	draw_rect(bar, COLOR_WATER)
	# The fish's zone (bar value 0 is the bottom)
	var zone_top := _to_y(bar, _sim.zone_center + _sim.challenge.zone_size / 2.0)
	var zone_bottom := _to_y(bar, _sim.zone_center - _sim.challenge.zone_size / 2.0)
	var in_zone := _sim.is_marker_in_zone()
	draw_rect(Rect2(bar.position.x, zone_top, bar.size.x, zone_bottom - zone_top),
		COLOR_ZONE_ACTIVE if in_zone else COLOR_ZONE)
	# The player's marker
	var marker_y := _to_y(bar, _sim.marker)
	draw_rect(Rect2(bar.position.x - 4.0, marker_y - 4.0, bar.size.x + 8.0, 8.0), COLOR_BORDER)
	draw_rect(Rect2(bar.position.x - 2.0, marker_y - 2.0, bar.size.x + 4.0, 4.0), COLOR_MARKER)
	# The catch meter, filling from the bottom
	var meter := Rect2(bar.end.x + BORDER + GAP, bar.position.y, METER_WIDTH, BAR_SIZE.y)
	draw_rect(meter.grow(BORDER), COLOR_BORDER)
	var fill := meter.size.y * _sim.progress
	draw_rect(Rect2(meter.position.x, meter.end.y - fill, meter.size.x, fill),
		COLOR_METER if _sim.progress > 0.25 else COLOR_METER_LOW)


func _to_y(bar: Rect2, value: float) -> float:
	return bar.end.y - clampf(value, 0.0, 1.0) * bar.size.y
