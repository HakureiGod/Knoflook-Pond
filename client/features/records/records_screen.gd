class_name RecordsScreen
extends Control
## The notice board: today's requests from the stall keepers, and the records: the heaviest of each kind of fish and who caught it, and the top 10 for kinds
## found, best stone skip and fish caught, with the player's own place. Online the server knows
## everyone's records; offline the board shows just this player. Opened at the board at Forest Pond.

signal open_changed(is_open: bool)

enum Tab { TODAY, FISH, KINDS, SKIPS, CAUGHT }

const TAB_NAMES := ["Today's requests", "Biggest fish", "Kinds found", "Stone skips", "Fish caught"]
const VALUE_WORDS := {Tab.KINDS: ["kind", "kinds"], Tab.SKIPS: ["skip", "skips"], Tab.CAUGHT: ["fish", "fish"]}
const BOARD_KEYS := {Tab.KINDS: "kinds", Tab.SKIPS: "skips", Tab.CAUGHT: "caught"}
const LIST_SIZE := Vector2(880.0, 400.0)
const COLOR_PANEL := Color("1f2a30f0")
const COLOR_ROW := Color("2c3b43")
const COLOR_MINE := Color("5a4a22")
const COLOR_TEXT := Color("f2ede0")
const COLOR_GOLD := Color("ffd166")
const COLOR_FAINT := Color("b8b2a2")
const COLOR_SHADOW := Color("2a1d0e")

var _board: Dictionary = {}
var _tab := Tab.TODAY
var _waiting := false
var _title: Label
var _note: Label
var _tab_buttons: Array[Button] = []
var _list: VBoxContainer
var _footer: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false
	GameSession.authority.records_received.connect(_on_records)
	GameSession.authority.requests_changed.connect(func() -> void:
		if visible and _tab == Tab.TODAY:
			_refresh())


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	visible = true
	_waiting = true
	_refresh()
	open_changed.emit(true)
	GameSession.authority.request_records()


func close() -> void:
	if not visible:
		return
	visible = false
	open_changed.emit(false)


func show_tab(tab: Tab) -> void:
	_tab = tab
	_refresh()


## "1st", "2nd", "3rd", "4th", "11th", "22nd"...
static func ordinal(n: int) -> String:
	var suffix := "th"
	if n % 100 < 11 or n % 100 > 13:
		match n % 10:
			1: suffix = "st"
			2: suffix = "nd"
			3: suffix = "rd"
	return "%d%s" % [n, suffix]


## "1 skip", "9 skips".
static func amount(tab: Tab, value: int) -> String:
	var words: Array = VALUE_WORDS[tab]
	return "%d %s" % [value, words[0] if value == 1 else words[1]]


func _on_records(board: Dictionary) -> void:
	_board = board
	_waiting = false
	if visible:
		_refresh()


func _refresh() -> void:
	var online := GameSession.authority.is_online()
	var players := int(_board.get("players", 0))
	_title.text = "Notice board"
	if _tab == Tab.TODAY:
		_note.text = "The stall keepers are asking for fish. New requests every day at midnight.\nFishing contests: every half hour on the clock, in every place (online)."
	elif _waiting and _board.is_empty():
		_note.text = "Reading the board..."
	elif online:
		_note.text = "Everyone who has played online: %d %s." % [players, "player" if players == 1 else "players"]
	else:
		_note.text = "Offline: just your own records. Play online to see everyone's."
	for i: int in _tab_buttons.size():
		_tab_buttons[i].button_pressed = i == _tab
	for child: Node in _list.get_children():
		child.queue_free()
	_footer.text = ""
	if _tab == Tab.TODAY:
		_fill_today()
		return
	if _board.is_empty():
		return
	if _tab == Tab.FISH:
		_fill_fish()
	else:
		_fill_ranking(_tab)


func _fill_today() -> void:
	var authority := GameSession.authority
	var requests := authority.todays_requests()
	var done := 0
	for request: Dictionary in requests:
		_list.add_child(RequestCard.make(str(request.keeper), false))
		if authority.is_request_done(str(request.keeper)):
			done += 1
	_footer.text = "All done for today. See you tomorrow!" if done == requests.size() and done > 0 \
		else "%d of %d done today. Hand fish over at the stall that asked." % [done, requests.size()]


func _fill_fish() -> void:
	var records: Array = _board.get("fish", [])
	var journal := GameSession.authority.player.journal
	if records.is_empty():
		_list.add_child(_make_label("No fish on the board yet. Go catch one!", 18, COLOR_FAINT))
	for record: Variant in records:
		if not record is Dictionary:
			continue
		var fish_def := ContentDB.fish(StringName(str(record.get("fish", ""))))
		if fish_def == null:
			continue
		var mine := bool(record.get("mine", false))
		var row := _make_row(mine)
		var sprite := TextureRect.new()
		sprite.texture = ContentDB.fish_sprite(fish_def)
		sprite.modulate = Color.WHITE if fish_def.has_sprite() else fish_def.placeholder_color
		sprite.custom_minimum_size = Vector2(64, 30)
		sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.add_child(sprite)
		var fish_name := _make_label(fish_def.display_name, 18, CatchCard.RARITY_COLORS[fish_def.rarity].lightened(0.25))
		fish_name.custom_minimum_size.x = 170
		row.add_child(fish_name)
		var kg := _make_label("%.2f kg" % float(record.get("kg", 0.0)), 18, COLOR_GOLD if mine else COLOR_TEXT)
		kg.custom_minimum_size.x = 100
		row.add_child(kg)
		var holder_text := str(record.get("name", ""))
		if mine and GameSession.authority.is_online():
			holder_text += " (you)"
		var holder := _make_label(holder_text, 18, COLOR_GOLD if mine else COLOR_TEXT)
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(holder)
		var own := journal.entry(fish_def.id)
		if not mine and not own.is_empty():
			var yours := _make_label("yours: %.2f kg" % float(own.heaviest_kg), 14, COLOR_FAINT)
			yours.clip_text = false
			row.add_child(yours)
		_list.add_child(row.get_parent())
	var missing := ContentDB.all_fish().size() - records.size()
	if missing > 0 and not records.is_empty():
		_list.add_child(_make_label("%d %s nobody has caught yet." % [missing, "kind" if missing == 1 else "kinds"], 16, COLOR_FAINT))
	var me: Dictionary = _board.get("me", {})
	var held := int(me.get("fish_records", 0))
	if GameSession.authority.is_online():
		_footer.text = "You hold %d %s." % [held, "record" if held == 1 else "records"] if held > 0 else "You don't hold a record yet: catch a heavier one!"


func _fill_ranking(tab: Tab) -> void:
	var key: String = BOARD_KEYS[tab]
	var rows: Array = _board.get(key, [])
	if rows.is_empty():
		_list.add_child(_make_label("Nobody on this list yet.", 18, COLOR_FAINT))
	var place := 0
	var last_value := -1
	for i: int in rows.size():
		var entry: Dictionary = rows[i]
		var value := int(entry.get("value", 0))
		if value != last_value:
			place = i + 1
			last_value = value
		_add_ranking_row(tab, place, str(entry.get("name", "")), value, bool(entry.get("mine", false)))
	var me: Dictionary = _board.get("me", {})
	var mine: Dictionary = me.get(key, {})
	var rank := int(mine.get("rank", 0))
	if rank == 0:
		_footer.text = {Tab.KINDS: "Catch a fish to get on this list.", Tab.SKIPS: "Skip a stone to get on this list.",
			Tab.CAUGHT: "Catch a fish to get on this list."}[tab]
		return
	var shown := rows.any(func(row: Dictionary) -> bool: return bool(row.get("mine", false)))
	if not shown:
		_list.add_child(_make_label("...", 18, COLOR_FAINT))
		_add_ranking_row(tab, rank, "You", int(mine.get("value", 0)), true)
	_footer.text = "You are %s with %s." % [ordinal(rank), amount(tab, int(mine.get("value", 0)))]


func _add_ranking_row(tab: Tab, place: int, player_name: String, value: int, mine: bool) -> void:
	var row := _make_row(mine)
	var color := COLOR_GOLD if mine else COLOR_TEXT
	var place_label := _make_label(ordinal(place), 20, COLOR_GOLD if place == 1 else color)
	place_label.custom_minimum_size.x = 70
	place_label.clip_text = false
	row.add_child(place_label)
	var name_label := _make_label(player_name + (" (you)" if mine and player_name != "You" and GameSession.authority.is_online() else ""), 20, color)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var value_label := _make_label(amount(tab, value), 20, color)
	value_label.clip_text = false
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.custom_minimum_size.x = 120
	row.add_child(value_label)
	_list.add_child(row.get_parent())


## A highlighted row (gold for the player's own) holding an HBox to fill.
func _make_row(mine: bool) -> HBoxContainer:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_MINE if mine else COLOR_ROW
	style.set_corner_radius_all(4)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	return row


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
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_title = _make_label("Notice board", 26, COLOR_TEXT)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var close_button := Button.new()
	close_button.text = "Close"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(96, 40)
	close_button.add_theme_font_size_override("font_size", 18)
	close_button.pressed.connect(close)
	header.add_child(close_button)
	_note = _make_label("", 16, COLOR_FAINT)
	column.add_child(_note)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	column.add_child(tabs)
	for i: int in TAB_NAMES.size():
		var button := Button.new()
		button.text = TAB_NAMES[i]
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(170, 40)
		button.add_theme_font_size_override("font_size", 18)
		button.pressed.connect(show_tab.bind(i))
		tabs.add_child(button)
		_tab_buttons.append(button)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = LIST_SIZE
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)
	_footer = _make_label("", 18, COLOR_GOLD)
	column.add_child(_footer)


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", COLOR_SHADOW)
	label.add_theme_constant_override("outline_size", 4)
	label.clip_text = true
	return label
