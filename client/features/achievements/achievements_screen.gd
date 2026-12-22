class_name AchievementsScreen
extends Control
## Every achievement: what to do, how far you are, and what it earns. An earned one has a gold edge
## and a button to wear its title (others see it under your name online). Opened with K or the
## Achievements button in the bag. The authority keeps count (AchievementRules); this only shows it.

signal open_changed(is_open: bool)

const COLUMNS := 2
const CARD_SIZE := Vector2(452.0, 104.0)
const COLOR_PANEL := Color("1f2a30f0")
const COLOR_EARNED := Color("2c3b43")
const COLOR_OPEN := Color("26333a")
const COLOR_TEXT := Color("f2ede0")
const COLOR_DIM := Color("a9b3b0")
const COLOR_GOLD := Color("ffd166")
const COLOR_BAR := Color("9fd8ff")

var _title: Label
var _wearing: Label
var _grid: GridContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false
	GameSession.authority.achievements_changed.connect(func() -> void:
		if visible:
			_refresh())


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	_refresh()
	visible = true
	open_changed.emit(true)


func close() -> void:
	if visible:
		visible = false
		open_changed.emit(false)


func _refresh() -> void:
	var player := GameSession.authority.player
	var list := ContentDB.achievements()
	var all_fish := ContentDB.all_fish()
	var facts := player.achievement_facts()
	_title.text = "Achievements  %d/%d" % [player.achievements.size(), list.all.size()]
	_wearing.text = "No title" if player.title.is_empty() else "Your title: %s" % list.title_of(player.title)
	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	for achievement: Dictionary in list.all:
		var earned: bool = achievement.id in player.achievements
		_grid.add_child(_make_card(achievement, earned, player.title == achievement.id,
			AchievementRules.progress(achievement, facts, all_fish), AchievementRules.target(achievement, all_fish)))


func _make_card(achievement: Dictionary, earned: bool, worn: bool, have: int, needed: int) -> Control:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_EARNED if earned else COLOR_OPEN
	style.border_color = COLOR_GOLD
	style.set_border_width_all(3 if earned else 0)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	var card := PanelContainer.new()
	card.custom_minimum_size = CARD_SIZE
	card.add_theme_stylebox_override("panel", style)
	card.mouse_filter = Control.MOUSE_FILTER_PASS  # so a touch drag still scrolls the list
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 1)
	row.add_child(column)
	column.add_child(_label(achievement.name, 18, COLOR_GOLD if earned else COLOR_TEXT))
	column.add_child(_label(achievement.text, 15, COLOR_TEXT))
	var earns := "Title: %s" % achievement.title
	if not String(achievement.reward).is_empty():
		earns += "  +  %s" % ContentDB.cosmetic_options().item(achievement.reward).name
	column.add_child(_label(earns, 14, COLOR_DIM))
	if earned:
		var button := _button("Wearing" if worn else "Wear title", func() -> void:
			GameSession.authority.request_title("" if worn else str(achievement.id)))
		button.toggle_mode = true
		button.button_pressed = worn
		button.custom_minimum_size = Vector2(112, 44)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(button)
	else:
		var side := VBoxContainer.new()
		side.alignment = BoxContainer.ALIGNMENT_CENTER
		side.custom_minimum_size = Vector2(112, 0)
		row.add_child(side)
		var count := _label("%d / %d" % [mini(have, needed), needed], 15, COLOR_TEXT)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		side.add_child(count)
		side.add_child(_bar(float(have) / maxi(needed, 1)))
	return card


func _bar(amount: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.step = 0.0
	bar.value = clampf(amount, 0.0, 1.0)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 12)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.45)
	var fill := StyleBoxFlat.new()
	fill.bg_color = COLOR_BAR
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(event: InputEvent) -> void:
		var mouse := event as InputEventMouseButton
		if mouse != null and mouse.pressed:
			close())
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL
	style.border_color = Color("e8e2d0")
	style.set_border_width_all(4)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(16)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	column.add_child(header)
	_title = _label("Achievements", 26, COLOR_TEXT)
	header.add_child(_title)
	_wearing = _label("", 18, COLOR_GOLD)
	_wearing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wearing.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wearing.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_wearing)
	header.add_child(_button("Close", close))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(CARD_SIZE.x * COLUMNS + 8.0 * (COLUMNS - 1) + 12.0, 500.0)
	column.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_grid)


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(96, 40)
	button.add_theme_font_size_override("font_size", 16)
	button.pressed.connect(on_pressed)
	return button
