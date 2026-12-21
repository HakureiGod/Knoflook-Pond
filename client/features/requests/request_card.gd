class_name RequestCard
extends PanelContainer
## One stall keeper's request for today: the fish, how many the player has, what it pays and, at the
## stall itself, a "Hand over" button. Used on top of each stall's screen and on the notice board.
## The authority decides (request_deliver); the card refreshes when the bag or the requests change.

const COLOR_CARD := Color("4a3a1e")
const COLOR_DONE := Color("2c3b43")
const COLOR_TEXT := Color("f2ede0")
const COLOR_GOLD := Color("ffd166")
const COLOR_FAINT := Color("c9c2b0")

var keeper_id := ""
## At the stall the fish can be handed over; the notice board only shows the request.
var at_stall := true

var _style := StyleBoxFlat.new()
var _sprite: TextureRect
var _title: Label
var _line: Label
var _reward: Label
var _button: Button


static func make(keeper: String, with_button := true) -> RequestCard:
	var card := RequestCard.new()
	card.name = "RequestCard"
	card.keeper_id = keeper
	card.at_stall = with_button
	return card


func _ready() -> void:
	_build()
	var authority := GameSession.authority
	authority.inventory_changed.connect(refresh)
	authority.requests_changed.connect(refresh)
	refresh()


## Where a fish lives, with the level if the player can't go there yet.
static func where_text(fish_def: FishDef, xp: int) -> String:
	var names: PackedStringArray = []
	for id: StringName in fish_def.locations:
		var place := ContentDB.location(id)
		if place == null:
			continue
		var locked := ProgressionRules.level_for(xp, ContentDB.fishing_settings()) < place.unlock_level
		names.append(place.display_name + (" (level %d)" % place.unlock_level if locked else ""))
	return " or ".join(names)


func refresh() -> void:
	var authority := GameSession.authority
	var request := authority.request_of(keeper_id)
	visible = not request.is_empty()
	if request.is_empty():
		return
	var keeper := ContentDB.request_settings().keeper(keeper_id)
	var fish_def := ContentDB.fish(StringName(str(request.fish)))
	var count := int(request.count)
	var have := mini(authority.fish_in_bag(fish_def.id), count)
	var done := authority.is_request_done(keeper_id)
	var ready_now := not done and have >= count
	_sprite.texture = ContentDB.fish_sprite(fish_def)
	_sprite.modulate = Color.WHITE if fish_def.has_sprite() else fish_def.placeholder_color
	_style.bg_color = COLOR_DONE if done else COLOR_CARD
	_style.border_color = COLOR_GOLD if ready_now else _style.bg_color.lightened(0.2)
	var who := "" if at_stall else "%s: " % keeper.name
	_title.text = "%s%d %s" % ["Today's request: " if at_stall else who, count, fish_def.display_name]
	if done:
		_line.text = "Done, thank you! Come back tomorrow."
	else:
		_line.text = "%d of %d in your bag  ·  %s" % [have, count, where_text(fish_def, authority.player.xp)]
		if at_stall and not (keeper.lines as Array).is_empty():
			var lines: Array = keeper.lines
			_line.text = "\"%s\"\n%s" % [lines[authority.request_day % lines.size()], _line.text]
	_reward.text = "Done" if done else "%d coins\n%d XP" % [int(request.coins), int(request.xp)]
	_reward.add_theme_color_override("font_color", COLOR_FAINT if done else COLOR_GOLD)
	_button.visible = at_stall and not done
	_button.disabled = not ready_now


func _build() -> void:
	_style.set_corner_radius_all(4)
	_style.set_border_width_all(2)
	_style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", _style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	_sprite = TextureRect.new()
	_sprite.custom_minimum_size = Vector2(72, 40)
	_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(_sprite)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	_title = _label(19, COLOR_TEXT)
	words.add_child(_title)
	_line = _label(15, COLOR_FAINT)
	words.add_child(_line)
	_reward = _label(17, COLOR_GOLD)
	_reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_reward.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_reward)
	_button = Button.new()
	_button.text = "Hand over"
	_button.focus_mode = Control.FOCUS_NONE
	_button.custom_minimum_size = Vector2(120, 44)
	_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_button.add_theme_font_size_override("font_size", 18)
	_button.pressed.connect(func() -> void: GameSession.authority.request_deliver(keeper_id))
	row.add_child(_button)


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
