class_name ContestPanel
extends PanelContainer
## The fishing contest in this place, at the right of the screen: the countdown before it starts, the
## clock and the top 3 while it runs, and the result for a while afterwards. Online only; the server
## runs contests (data/contests.json) and `authority.contest` holds what it last said.

const WIDTH := 262.0
const TOP := 128.0
const RESULT_SECONDS := 20.0
const KIND_NAMES := {"biggest": "Biggest fish", "most": "Most fish"}
const COLOR_TEXT := Color("f2ede0")
const COLOR_DIM := Color("a9b3b0")
const COLOR_GOLD := Color("ffd166")

var _heading: Label
var _clock: Label
var _rows: VBoxContainer
var _bottom: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -24.0 - WIDTH
	offset_right = -24.0
	offset_top = TOP
	offset_bottom = TOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color("1f2a30d8")
	style.border_color = COLOR_GOLD
	style.border_width_left = 4
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	style.content_margin_left = 14.0
	add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	add_child(column)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(top)
	_heading = _label(17, COLOR_GOLD)
	_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_heading)
	_clock = _label(17, COLOR_TEXT)
	top.add_child(_clock)
	_rows = VBoxContainer.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_theme_constant_override("separation", 0)
	column.add_child(_rows)
	_bottom = _label(14, COLOR_DIM)
	_bottom.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bottom.custom_minimum_size.x = WIDTH - 24.0
	column.add_child(_bottom)
	GameSession.authority.contest_changed.connect(_refresh)
	_refresh()


func _process(_delta: float) -> void:
	if not visible:
		return
	var left := seconds_left(GameSession.authority.contest)
	_clock.text = clock_text(left)
	if left <= 0.0 and str(GameSession.authority.contest.get("phase", "")) == "over":
		visible = false


static func seconds_left(contest: Dictionary) -> float:
	return maxf((float(contest.get("ends_at", 0)) - Time.get_ticks_msec()) / 1000.0, 0.0)


## "9:05"
static func clock_text(seconds: float) -> String:
	var whole := ceili(seconds)
	return "%d:%02d" % [whole / 60, whole % 60]


## "8.25 kg", "1 fish", "3 fish"
static func value_text(kind: String, value: float) -> String:
	return "%.2f kg" % value if kind == "biggest" else "%d fish" % roundi(value)


func _refresh() -> void:
	var contest := GameSession.authority.contest
	var phase := str(contest.get("phase", ""))
	visible = not phase.is_empty()
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	if not visible:
		return
	var kind := str(contest.kind)
	var rows: Array = contest.rows
	var rank := int(contest.rank)
	_clock.visible = phase != "over"
	_heading.text = {"soon": "Contest in", "on": KIND_NAMES.get(kind, "Contest"), "over": "Contest over"}.get(phase, "")
	for i: int in rows.size():
		var row: Dictionary = rows[i]
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var color := COLOR_GOLD if bool(row.mine) else COLOR_TEXT
		var name_label := _label(16, color)
		name_label.text = "%d. %s" % [i + 1, row.name]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.clip_text = true
		line.add_child(name_label)
		var value := _label(16, color)
		value.text = value_text(kind, float(row.value))
		line.add_child(value)
		_rows.add_child(line)
	match phase:
		"soon":
			_bottom.text = "%s wins. It lasts %d minutes." % [KIND_NAMES.get(kind, ""), int(contest.minutes)]
		"on":
			if rank == 0:
				_bottom.text = "Land a fish to join in!"
			elif rank > rows.size():
				_bottom.text = "You're %s with %s" % [RecordsScreen.ordinal(rank), value_text(kind, float(contest.value))]
			else:
				_bottom.text = "You're in the lead!" if rank == 1 else "You're %s" % RecordsScreen.ordinal(rank)
		"over":
			_bottom.text = result_text(contest)
	reset_size()


## What the player got out of it.
static func result_text(contest: Dictionary) -> String:
	var rank := int(contest.rank)
	if rank == 0:
		return "Nobody caught a fish this time." if (contest.rows as Array).is_empty() else "Join in next time!"
	var coins := "+%d coins" % int(contest.coins)
	if bool(contest.win):
		return "You won! %s" % coins
	if int(contest.fishers) == 1:
		return "You were the only one fishing. %s" % coins
	return "You came %s. %s" % [RecordsScreen.ordinal(rank), coins]


func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
