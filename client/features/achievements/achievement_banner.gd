class_name AchievementBanner
extends PanelContainer
## The strip that drops in at the top when an achievement is earned, one at a time. It takes them
## from the authority's `new_achievements`, and waits while `can_show` says no (showing off a catch,
## a menu). Many at once (progress from before achievements existed) share a single banner.

const SHOW_SECONDS := 4.0
const SLIDE_SECONDS := 0.3
const TOP := 128.0
## More than this many waiting: one banner for all of them.
const MOST_IN_A_ROW := 3

## Whether a banner may appear now.
var can_show := Callable()
var _heading: Label
var _text: Label
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color("1f2a30f0")
	style.border_color = Color("ffd166")
	style.set_border_width_all(4)
	style.set_corner_radius_all(6)
	style.content_margin_left = 26.0
	style.content_margin_right = 26.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	add_child(column)
	_heading = _label(22, Color("ffd166"))
	column.add_child(_heading)
	_text = _label(16, Color("f2ede0"))
	column.add_child(_text)
	visible = false


func _process(_delta: float) -> void:
	var waiting := GameSession.authority.new_achievements
	if visible or waiting.is_empty() or (can_show.is_valid() and not can_show.call()):
		return
	if waiting.size() > MOST_IN_A_ROW:
		_show("%d achievements earned!" % waiting.size(), "Open your bag to see them and pick a title")
		waiting.clear()
		return
	var achievement := ContentDB.achievements().get_one(waiting.pop_front())
	if achievement.is_empty():
		return  # a newer server knows one that this game doesn't
	var earns := "New title: %s" % achievement.title
	if not String(achievement.reward).is_empty():
		earns += "  +  %s" % ContentDB.cosmetic_options().item(achievement.reward).name
	_show("Achievement: %s" % achievement.name, "%s\n%s" % [achievement.text, earns])


func _show(heading: String, text: String) -> void:
	_heading.text = heading
	_text.text = text
	reset_size()
	visible = true
	modulate.a = 0.0
	position.y = TOP - 30.0
	Sound.play(&"achievement", 1.0, 0.0)
	_tween = create_tween()
	_tween.tween_property(self, "position:y", TOP, SLIDE_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(self, "modulate:a", 1.0, SLIDE_SECONDS)
	_tween.tween_interval(SHOW_SECONDS)
	_tween.tween_property(self, "modulate:a", 0.0, SLIDE_SECONDS)
	_tween.tween_callback(func() -> void: visible = false)


func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
